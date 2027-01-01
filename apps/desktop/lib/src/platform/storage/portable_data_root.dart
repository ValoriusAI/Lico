import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:licoup/src/platform/storage/client_workspace_manifest.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

export 'package:licoup/src/platform/storage/client_workspace_manifest.dart'
    show ClientWorkspaceManifest, ClientWorkspaceManifestStore;

final Object _appManagedWriterZoneKey = Object();

/// OS error codes indicating another process holds an exclusive or sharing
/// lock on a file (POSIX EAGAIN/EACCES/EWOULDBLOCK and Win32
/// ERROR_SHARING_VIOLATION/ERROR_LOCK_VIOLATION/ERROR_USER_MAPPED_FILE).
const fileLockContentionErrorCodes = <int>{11, 13, 32, 33, 35, 1224};

/// Returns true when [error] represents lock contention rather than a fatal
/// storage or permission failure.
bool isFileLockContentionError(FileSystemException error) =>
    fileLockContentionErrorCodes.contains(error.osError?.errorCode);

enum DataHomeSelectionSource {
  launchArgument,
  explicitEnvironment,
  legacyEnvironment,
  saved,
  defaultHome,
  migrationRecovery,
  mobileSandbox,
  testOverride,
}

final class DataHomeSelection {
  const DataHomeSelection({required this.path, required this.source});

  final String path;
  final DataHomeSelectionSource source;

  bool get managed => switch (source) {
    DataHomeSelectionSource.launchArgument ||
    DataHomeSelectionSource.explicitEnvironment ||
    DataHomeSelectionSource.legacyEnvironment ||
    DataHomeSelectionSource.migrationRecovery ||
    DataHomeSelectionSource.testOverride => true,
    _ => false,
  };
}

final class MissingSavedDataHome implements Exception {
  const MissingSavedDataHome(this.path);

  final String path;

  @override
  String toString() => 'saved_data_home_unavailable';
}

class PortableDataRoot {
  static const productDirectoryName = 'Lico';
  static const legacyProductDirectoryName = 'LicoUp';
  static const portableDataDirectoryName = 'portable-data';

  /// Default home-directory state folder for desktop installations.
  static const homeStateDirectoryName = '.lico';

  /// Retired legacy home-directory state folder migrated once on startup.
  static const legacyHomeStateDirectoryName = '.lico-up';

  static const _legacyLockRelativePaths = <List<String>>[
    ['.licoup-workspace.json.lock'],
    ['client.instance.lock'],
    ['client-state', 'client.instance.lock'],
    ['client-state', 'conversation-runtime', 'host-owner.lock'],
    ['host-owner.lock'],
    ['daemon.lock'],
    ['runtime', 'conversation-host.lock'],
    ['conversation-host.lock'],
    ['data-home-access.lock'],
  ];

  PortableDataRoot({
    List<String> launchArguments = const [],
    Directory? dataDirectoryOverride,
    this.requireInstance,
    this.prepareLegacyHome,
    Map<String, String>? environmentOverride,
    bool? mobileRuntimeOverride,
    Future<Directory> Function()? applicationSupportDirectoryResolver,
    ClientWorkspaceManifestStore? workspaceManifestStore,
  }) : _launchHome = _parseLaunchHome(launchArguments),
       _dataDirectoryOverride = dataDirectoryOverride,
       _environmentOverride = environmentOverride,
       _mobileRuntimeOverride = mobileRuntimeOverride,
       _applicationSupportDirectoryResolver =
           applicationSupportDirectoryResolver ??
           getApplicationSupportDirectory,
       _workspaceManifestStore =
           workspaceManifestStore ?? ClientWorkspaceManifestStore();

  final Future<void> Function()? requireInstance;
  final Future<bool> Function()? prepareLegacyHome;
  Future<DataHomeSelection>? _selecting;
  final String? _launchHome;
  final Directory? _dataDirectoryOverride;
  final Map<String, String>? _environmentOverride;
  final bool? _mobileRuntimeOverride;
  final Future<Directory> Function() _applicationSupportDirectoryResolver;
  final ClientWorkspaceManifestStore _workspaceManifestStore;
  Directory? _cachedDataDir;
  DataHomeSelection? _cachedSelection;
  bool _acceptAppManagedWrites = true;
  int _activeAppManagedWrites = 0;
  Completer<void>? _appManagedWritesDrained;

  /// Drop the macOS data-volume firmlink prefix so a home path and the same
  /// path under that prefix classify as the same location.
  static const macosDataVolumePrefix =
      '/System'
      '/Volumes'
      '/Data';

  static String stripMacosDataVolume(String path) {
    const prefix = macosDataVolumePrefix;
    if (path == prefix) {
      return '/';
    }
    if (path.startsWith('$prefix/')) {
      return path.substring(prefix.length);
    }
    return path;
  }

  Future<Directory> dataDirectory() async {
    final selection = await dataHomeSelection();
    final directory = _cachedDataDir ?? Directory(selection.path);
    if (selection.source == DataHomeSelectionSource.saved &&
        !await directory.exists()) {
      throw MissingSavedDataHome(selection.path);
    }
    if (_cachedDataDir != null) return _cachedDataDir!;
    _cachedDataDir = await _prepareDataDirectory(directory);
    return _cachedDataDir!;
  }

  Future<File> bootInstanceLockFile() async {
    if (_dataDirectoryOverride != null || _isMobileRuntime) {
      final directory = await clientDirectory();
      return File(p.join(directory.path, 'client.instance.lock'));
    }
    final primaryLocator = _dataHomeLocatorFileFor(
      macWindowsDir: 'Lico',
      xdgDir: 'lico',
    );
    return File(p.join(primaryLocator.parent.path, 'client.instance.lock'));
  }

  /// Inspection must not trigger a first-time migration or create a root.
  DataHomeSelection? get resolvedSelection => _cachedSelection;

  Future<DataHomeSelection> dataHomeSelection() async {
    // Concurrent state readers must share one migration attempt and one root.
    return _cachedSelection ??= await (_selecting ??=
        _resolveDataHomeSelection().whenComplete(() => _selecting = null));
  }

  static String? _parseLaunchHome(List<String> arguments) {
    String? home;
    for (var index = 0; index < arguments.length; index++) {
      final argument = arguments[index];
      if (argument != '--data-home' && !argument.startsWith('--data-home=')) {
        continue;
      }
      final value = argument == '--data-home'
          ? (++index < arguments.length ? arguments[index] : '')
          : argument.substring('--data-home='.length);
      if (home != null || value.trim().isEmpty || value.startsWith('--')) {
        throw const FormatException('invalid_data_home_argument');
      }
      home = p.normalize(p.absolute(value));
    }
    return home;
  }

  String? get _testHome {
    const licoHome = String.fromEnvironment('LICO_TEST_DATA_HOME');
    const legacyHome = String.fromEnvironment('LICOUP_TEST_DATA_HOME');
    final home = licoHome.isNotEmpty ? licoHome : legacyHome;
    return _environmentOverride == null && home.isNotEmpty ? home : null;
  }

  // Recovery must be able to check launch authority without reading a damaged locator.
  bool get managedDataHome =>
      _dataDirectoryOverride != null ||
      (!_isMobileRuntime &&
          (_launchHome != null ||
              _testHome != null ||
              _usableEnvironmentPath(_environment['LICO_HOME']) != null ||
              _usableEnvironmentPath(_environment['LICO_PORTABLE_DIR']) !=
                  null ||
              _usableEnvironmentPath(_environment['LICOUP_HOME']) != null ||
              _usableEnvironmentPath(_environment['LICOUP_PORTABLE_DIR']) !=
                  null));

  Future<bool> missingSavedDataHome() async {
    final selection = await dataHomeSelection();
    return selection.source == DataHomeSelectionSource.saved &&
        !await Directory(selection.path).exists();
  }

  Future<DataHomeSelection> _resolveDataHomeSelection() async {
    await requireInstance?.call();
    if (_dataDirectoryOverride != null) {
      return DataHomeSelection(
        path: p.normalize(p.absolute(_dataDirectoryOverride.path)),
        source: DataHomeSelectionSource.testOverride,
      );
    }
    // Mobile state stays in the application container and ignores desktop
    // environment and locator settings.
    if (_isMobileRuntime) {
      final directory = await _systemDataDirectory();
      return DataHomeSelection(
        path: p.normalize(p.absolute(directory.path)),
        source: DataHomeSelectionSource.mobileSandbox,
      );
    }

    if (_launchHome case final String home) {
      return DataHomeSelection(
        path: home,
        source: DataHomeSelectionSource.launchArgument,
      );
    }
    if (_testHome case final String home) {
      return DataHomeSelection(
        path: home,
        source: DataHomeSelectionSource.testOverride,
      );
    }
    for (final key in const [
      'LICO_HOME',
      'LICO_PORTABLE_DIR',
      'LICOUP_HOME',
      'LICOUP_PORTABLE_DIR',
    ]) {
      final path = _usableEnvironmentPath(_environment[key]);
      if (path == null) continue;
      return DataHomeSelection(
        path: p.normalize(p.absolute(path)),
        source: key.endsWith('_HOME')
            ? DataHomeSelectionSource.explicitEnvironment
            : DataHomeSelectionSource.legacyEnvironment,
      );
    }
    final prepare = prepareLegacyHome;
    if (prepare == null) await _migrateLegacyLocatorIfNeeded();
    final directory = await _systemDataDirectory();
    var saved = await _readSavedDataHome();
    var recovered = false;
    if (saved == null) {
      if (prepare == null) {
        await _migrateLegacyDataDirectoryIfNeeded();
      } else {
        recovered = !await _prepareDesktopHome(directory, prepare);
        saved = await _readSavedDataHome();
      }
    }
    return DataHomeSelection(
      path: p.normalize(p.absolute(saved ?? directory.path)),
      // Pin the new root for all CLI launches so the host cannot independently
      // retry the same failed migration or open a different store.
      source: recovered
          ? DataHomeSelectionSource.migrationRecovery
          : saved == null
          ? DataHomeSelectionSource.defaultHome
          : DataHomeSelectionSource.saved,
    );
  }

  // The bundled CLI owns migration and SQLite integrity checks. Never rename
  // a legacy store underneath it. Only pay for a native launch on upgrade.
  Future<bool> _prepareDesktopHome(
    Directory current,
    Future<bool> Function() prepare,
  ) async {
    final legacy = Directory(
      p.join(current.parent.path, legacyHomeStateDirectoryName),
    );
    final locator = _dataHomeLocatorFileFor(
      macWindowsDir: 'LicoUp',
      xdgDir: 'licoup',
    );
    try {
      final saved = await _readLocator(locator);
      if (saved == null && (await current.exists() || !await legacy.exists())) {
        return true;
      }
      await _assertDirectoryNotLocked(locator.parent);
      await _assertDirectoryNotLocked(legacy);
      final source = saved == null ? legacy : Directory(saved);
      if (!await source.exists()) return false;
      // Earlier helpers rename even an invalid database. Recognize a
      // truncated or non-SQLite source before handing them the directory.
      final database = File(
        p.join(source.path, 'stores', 'telostate', 'telostate.sqlite3'),
      );
      final type = await FileSystemEntity.type(
        database.path,
        followLinks: false,
      );
      if (type != FileSystemEntityType.notFound) {
        if (type != FileSystemEntityType.file ||
            await database.length() < 100) {
          return false;
        }
        final header = await database
            .openRead(0, 16)
            .fold<List<int>>([], (bytes, part) => bytes..addAll(part));
        if (String.fromCharCodes(header) != 'SQLite format 3\x00') return false;
      }
      return await prepare();
    } on FileSystemException {
      return false;
    } on FormatException {
      return false;
    } on StateError catch (error) {
      if (error.message != 'legacy_data_home_locked') rethrow;
      return false;
    }
  }

  String? _usableEnvironmentPath(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty ||
        trimmed.startsWith(r'$') ||
        trimmed.contains(r'${') ||
        trimmed.contains(r'${env:')) {
      return null;
    }
    return trimmed;
  }

  Future<String?> _readSavedDataHome() => _readLocator(
    _dataHomeLocatorFileFor(macWindowsDir: 'Lico', xdgDir: 'lico'),
  );

  Future<String?> _readLocator(File locator) async {
    final type = await FileSystemEntity.type(locator.path, followLinks: false);
    if (type == FileSystemEntityType.notFound) return null;
    if (type != FileSystemEntityType.file) {
      throw const FormatException('saved_data_home_invalid');
    }
    final bytes = <int>[];
    await for (final chunk in locator.openRead(0, 32 * 1024 + 1)) {
      bytes.addAll(chunk);
      if (bytes.length > 32 * 1024) {
        throw const FormatException('saved_data_home_invalid');
      }
    }
    final value = utf8.decode(bytes).trim();
    if (value.isEmpty || !p.isAbsolute(value)) {
      throw const FormatException('saved_data_home_invalid');
    }
    return value;
  }

  Future<void> _migrateLegacyLocatorIfNeeded() async {
    final primaryLocator = _dataHomeLocatorFileFor(
      macWindowsDir: 'Lico',
      xdgDir: 'lico',
    );
    final legacyLocator = _dataHomeLocatorFileFor(
      macWindowsDir: 'LicoUp',
      xdgDir: 'licoup',
    );
    final primaryType = await FileSystemEntity.type(
      primaryLocator.path,
      followLinks: false,
    );
    if (primaryType != FileSystemEntityType.notFound) return;
    final legacyType = await FileSystemEntity.type(
      legacyLocator.path,
      followLinks: false,
    );
    if (legacyType != FileSystemEntityType.file) return;

    await _assertDirectoryNotLocked(legacyLocator.parent);
    await primaryLocator.parent.create(recursive: true);
    try {
      await legacyLocator.rename(primaryLocator.path);
    } on FileSystemException catch (error) {
      if (error.osError?.errorCode != 18) rethrow;
      await _copyFileVerifyAndDelete(legacyLocator, primaryLocator);
    }
    // Remove legacy parent only if it is now empty.
    await _removeDirectoryIfEmpty(legacyLocator.parent);
  }

  Future<void> _migrateLegacyDataDirectoryIfNeeded() async {
    final home = PortableDataRoot.stripMacosDataVolume(_userHomePath);
    if (home.isEmpty) return;
    final targetDir = Directory(p.join(home, homeStateDirectoryName));
    final legacyDir = Directory(p.join(home, legacyHomeStateDirectoryName));

    final targetType = await FileSystemEntity.type(
      targetDir.path,
      followLinks: false,
    );
    if (targetType != FileSystemEntityType.notFound) return;
    final legacyType = await FileSystemEntity.type(
      legacyDir.path,
      followLinks: false,
    );
    if (legacyType != FileSystemEntityType.directory) return;

    final legacyLocator = _dataHomeLocatorFileFor(
      macWindowsDir: 'LicoUp',
      xdgDir: 'licoup',
    );
    await _assertDirectoryNotLocked(legacyLocator.parent);
    await _assertDirectoryNotLocked(legacyDir);
    try {
      await legacyDir.rename(targetDir.path);
    } on FileSystemException catch (error) {
      if (error.osError?.errorCode != 18) rethrow;
      await _copyDirectoryVerifyAndSwap(legacyDir, targetDir);
    }
  }

  Future<void> _assertDirectoryNotLocked(Directory directory) async {
    for (final segments in _legacyLockRelativePaths) {
      final candidate = File(p.joinAll([directory.path, ...segments]));
      final type = await FileSystemEntity.type(
        candidate.path,
        followLinks: false,
      );
      if (type != FileSystemEntityType.file) continue;
      RandomAccessFile? handle;
      try {
        handle = await candidate.open(mode: FileMode.append);
        await handle.lock(FileLock.exclusive);
        await handle.unlock();
      } on FileSystemException catch (error) {
        if (isFileLockContentionError(error)) {
          throw StateError('legacy_data_home_locked');
        }
        rethrow;
      } finally {
        await handle?.close();
      }
    }
  }

  Future<void> _copyFileVerifyAndDelete(File source, File target) async {
    final temp = File('${target.path}.migrating-$pid');
    try {
      final expectedBytes = await source.length();
      await source.copy(temp.path);
      if (await temp.length() != expectedBytes) {
        throw StateError('legacy_locator_migration_verify_failed');
      }
      await temp.rename(target.path);
      await source.delete();
    } catch (_) {
      if (await temp.exists()) {
        await temp.delete();
      }
      rethrow;
    }
  }

  Future<void> _copyDirectoryVerifyAndSwap(
    Directory source,
    Directory target,
  ) async {
    final staging = Directory('${target.path}.migrating-$pid');
    try {
      if (await staging.exists()) {
        await staging.delete(recursive: true);
      }
      final copiedSymlinks = <String>{};
      await _copyDirectoryRecursive(
        source,
        staging,
        destinationRoot: staging.path,
        copiedSymlinks: copiedSymlinks,
      );
      await _verifyDirectoryCopy(
        source,
        staging,
        copiedSymlinks: copiedSymlinks,
      );
      await staging.rename(target.path);
      await source.delete(recursive: true);
    } catch (_) {
      if (await staging.exists()) {
        await staging.delete(recursive: true);
      }
      rethrow;
    }
  }

  Future<void> _copyDirectoryRecursive(
    Directory source,
    Directory destination, {
    required String destinationRoot,
    required Set<String> copiedSymlinks,
  }) async {
    await destination.create(recursive: true);
    await for (final entity in source.list(followLinks: false)) {
      final name = p.basename(entity.path);
      final destPath = p.join(destination.path, name);
      if (entity is Directory) {
        await _copyDirectoryRecursive(
          entity,
          Directory(destPath),
          destinationRoot: destinationRoot,
          copiedSymlinks: copiedSymlinks,
        );
      } else if (entity is File) {
        await entity.copy(destPath);
      } else if (entity is Link) {
        final target = await entity.target();
        try {
          await Link(destPath).create(target);
        } on FileSystemException catch (error) {
          if (!Platform.isWindows || error.osError?.errorCode != 1314) {
            rethrow;
          }
          final resolvedTarget = p.isAbsolute(target)
              ? target
              : p.normalize(p.join(p.dirname(entity.path), target));
          final targetType = await FileSystemEntity.type(
            resolvedTarget,
            followLinks: true,
          );
          if (targetType == FileSystemEntityType.directory) {
            await _copyDirectoryRecursive(
              Directory(resolvedTarget),
              Directory(destPath),
              destinationRoot: destinationRoot,
              copiedSymlinks: copiedSymlinks,
            );
            copiedSymlinks.add(p.relative(destPath, from: destinationRoot));
          } else if (targetType == FileSystemEntityType.file) {
            await File(resolvedTarget).copy(destPath);
            copiedSymlinks.add(p.relative(destPath, from: destinationRoot));
          } else {
            rethrow;
          }
        }
      }
    }
  }

  Future<void> _verifyDirectoryCopy(
    Directory source,
    Directory destination, {
    Set<String> copiedSymlinks = const <String>{},
  }) async {
    await for (final entity in source.list(
      recursive: true,
      followLinks: false,
    )) {
      final rel = p.relative(entity.path, from: source.path);
      final type = await FileSystemEntity.type(entity.path, followLinks: false);
      final destPath = p.join(destination.path, rel);
      final destType = await FileSystemEntity.type(
        destPath,
        followLinks: false,
      );
      if (destType != type) {
        final allowedFallback =
            type == FileSystemEntityType.link &&
            copiedSymlinks.contains(rel) &&
            (destType == FileSystemEntityType.file ||
                destType == FileSystemEntityType.directory);
        if (!allowedFallback) {
          throw StateError('legacy_data_home_migration_verify_failed');
        }
      }
      if (type == FileSystemEntityType.file &&
          await File(destPath).length() != await File(entity.path).length()) {
        throw StateError('legacy_data_home_migration_verify_failed');
      }
    }
  }

  Future<void> _removeDirectoryIfEmpty(Directory directory) async {
    try {
      if (await directory.exists() && await directory.list().isEmpty) {
        await directory.delete();
      }
    } on FileSystemException {
      // Leave non-empty or concurrently modified legacy parent untouched.
    }
  }

  File _dataHomeLocatorFileFor({
    required String macWindowsDir,
    required String xdgDir,
  }) {
    final home = PortableDataRoot.stripMacosDataVolume(_userHomePath);
    if (home.isEmpty) {
      throw StateError('desktop state root requires HOME');
    }
    if (Platform.isMacOS) {
      return File(
        p.join(
          home,
          'Library',
          'Application Support',
          macWindowsDir,
          'data-home',
        ),
      );
    }
    if (Platform.isWindows) {
      final appData = (_environment['APPDATA'] ?? '').trim();
      return File(
        p.join(
          appData.isEmpty ? p.join(home, 'AppData', 'Roaming') : appData,
          macWindowsDir,
          'data-home',
        ),
      );
    }
    final xdg = (_environment['XDG_CONFIG_HOME'] ?? '').trim();
    return File(
      p.join(
        xdg.isNotEmpty && p.isAbsolute(xdg) ? xdg : p.join(home, '.config'),
        xdgDir,
        'data-home',
      ),
    );
  }

  Future<Directory> clientDirectory() async {
    final dataDir = await dataDirectory();
    final directory = Directory(p.join(dataDir.path, 'client-state'));
    // Reads also resolve their path through here; the idempotent mkdir is not
    // an app-managed document write, so it stays outside writer admission.
    // Document writes admit themselves, keeping the relocation drain intact.
    await directory.create(recursive: true);
    return directory;
  }

  Future<File> activityLogFile() async {
    final root = await clientDirectory();
    return File(p.join(root.path, 'activity', 'activity.jsonl'));
  }

  Future<Directory> snapshotDirectory() async {
    final root = await clientDirectory();
    return Directory(p.join(root.path, 'snapshots'));
  }

  Future<ClientWorkspaceManifest> loadWorkspaceManifest() =>
      withAppManagedWriter(() async {
        final directory = await dataDirectory();
        return _workspaceManifestStore.loadOrCreate(directory);
      });

  /// Runs one app-owned write under this composition's local root admission.
  /// Relocation closes admission and waits for all accepted writes before the
  /// native process releases its root lease and starts copying.
  Future<T> withAppManagedWriter<T>(Future<T> Function() operation) {
    if (identical(Zone.current[_appManagedWriterZoneKey], this)) {
      return operation();
    }
    if (!_acceptAppManagedWrites) {
      return Future<T>.error(StateError('data_home_writers_quiescing'));
    }
    _activeAppManagedWrites += 1;
    return runZoned<Future<T>>(
      () => _runAppManagedWriter(operation),
      zoneValues: <Object, Object>{_appManagedWriterZoneKey: this},
    );
  }

  Future<T> _runAppManagedWriter<T>(Future<T> Function() operation) async {
    try {
      return await operation();
    } finally {
      _activeAppManagedWrites -= 1;
      if (!_acceptAppManagedWrites &&
          _activeAppManagedWrites == 0 &&
          !(_appManagedWritesDrained?.isCompleted ?? true)) {
        _appManagedWritesDrained!.complete();
      }
    }
  }

  /// Permanently closes writes for this composition and waits for accepted
  /// operations. A replacement composition owns a new admission gate.
  Future<void> stopAppManagedWritersAndDrain() {
    _acceptAppManagedWrites = false;
    if (_activeAppManagedWrites == 0) return Future<void>.value();
    return (_appManagedWritesDrained ??= Completer<void>()).future;
  }

  Future<Directory> _prepareDataDirectory(Directory directory) async {
    // Same reasoning as clientDirectory(): path resolution serves reads, and
    // the idempotent mkdir is not an app-managed document write.
    await directory.create(recursive: true);
    return directory;
  }

  Map<String, String> get _environment =>
      _environmentOverride ?? Platform.environment;

  String get _userHomePath {
    final home = (_environment['HOME'] ?? _environment['USERPROFILE'] ?? '')
        .trim();
    if (home.isNotEmpty) return home;
    final drive = (_environment['HOMEDRIVE'] ?? '').trim();
    final path = (_environment['HOMEPATH'] ?? '').trim();
    if (drive.isEmpty || path.isEmpty) return '';
    return combineWindowsDrivePath(drive, path);
  }

  /// Combines Windows `HOMEDRIVE` and `HOMEPATH` without letting
  /// `package:path`'s `join('C:', r'\Users\...')` drop the drive letter.
  static String combineWindowsDrivePath(String drive, String path) {
    final trimmedDrive = drive.trim().replaceAll(RegExp(r'[\\/]+$'), '');
    final trimmedPath = path.trim();
    final combined = trimmedPath.startsWith(r'\') || trimmedPath.startsWith('/')
        ? '$trimmedDrive$trimmedPath'
        : '$trimmedDrive\\$trimmedPath';
    return p.windows.normalize(combined);
  }

  bool get _isMobileRuntime =>
      _mobileRuntimeOverride ?? (Platform.isAndroid || Platform.isIOS);

  Future<Directory> _systemDataDirectory() async {
    if (!_isMobileRuntime) {
      final home = PortableDataRoot.stripMacosDataVolume(_userHomePath);
      if (home.isEmpty) {
        throw StateError('desktop state root requires HOME');
      }
      final licoHome = Directory(p.join(home, homeStateDirectoryName));
      return licoHome;
    }
    final appSupport = await _applicationSupportDirectoryResolver();
    final target = Directory(
      p.join(appSupport.path, productDirectoryName, portableDataDirectoryName),
    );
    final legacy = Directory(
      p.join(
        appSupport.path,
        legacyProductDirectoryName,
        portableDataDirectoryName,
      ),
    );
    if (!await target.exists() && await legacy.exists()) {
      try {
        await target.parent.create(recursive: true);
        await legacy.rename(target.path);
      } on FileSystemException catch (error) {
        if (error.osError?.errorCode != 18) rethrow;
        await _copyDirectoryVerifyAndSwap(legacy, target);
      }
      await _removeDirectoryIfEmpty(legacy.parent);
    }
    return target;
  }
}

/// True for the [StateError] a write gets after
/// [PortableDataRoot.stopAppManagedWritersAndDrain] closed admission.
/// Fire-and-forget stores treat it as a stale write — the composition it
/// belonged to is gone — and drop it; awaited callers still see the failure.
bool isDataHomeWriteAdmissionClosed(Object error) =>
    error is StateError && error.message == 'data_home_writers_quiescing';
