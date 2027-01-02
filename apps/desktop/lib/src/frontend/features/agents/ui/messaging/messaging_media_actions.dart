import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:super_clipboard/super_clipboard.dart' as rich_clipboard;

import 'package:licoup/src/contracts/agent_conversation_models.dart';
import 'package:licoup/src/frontend/features/agents/ui/agent_conversation_image_attachments.dart';
import 'package:licoup/src/frontend/l10n/lico_strings.dart';
import 'package:licoup/src/frontend/shared/ui/lico_toast.dart';

typedef ClipboardImageWriter = Future<bool> Function(
  Uint8List bytes,
  String mediaType,
);
typedef SaveImageFilePicker = Future<String?> Function(
  String suggestedName,
  String extension,
);
typedef SaveImageDirectoryPicker = Future<String?> Function();
typedef SaveImageFileWriter = Future<void> Function(
  String path,
  Uint8List bytes,
);

/// Resolves raw bytes for one [AgentConversationImageAttachment] from either
/// inline base64 (`dataBase64` or `data:image/...;base64,...` data URL) or a
/// local file path (via [ConversationImageLoaderScope] first, then direct file
/// read fallback).
Future<Uint8List?> resolveConversationImageBytes(
  BuildContext context,
  AgentConversationImageAttachment image,
) async {
  final inlinePayload = image.dataBase64.trim();
  if (inlinePayload.isNotEmpty) {
    final decoded = _decodeBase64Payload(inlinePayload);
    if (decoded != null && decoded.isNotEmpty) return decoded;
  }

  final rawPath = image.filePath.trim();
  if (rawPath.isEmpty) return null;
  if (rawPath.startsWith('data:')) {
    final decoded = _decodeBase64Payload(rawPath);
    if (decoded != null && decoded.isNotEmpty) return decoded;
    return null;
  }

  final loader = ConversationImageLoaderScope.maybeOf(context);
  if (loader != null) {
    try {
      final loaded = await loader(
        localPath: rawPath,
        mediaType: image.mediaType,
      );
      if (loaded != null && loaded.isNotEmpty) return loaded;
    } on Object {
      // Fall through to direct local file read if loader fails.
    }
  }

  try {
    final file = File(rawPath);
    if (await file.exists()) {
      final bytes = await file.readAsBytes();
      if (bytes.isNotEmpty) return bytes;
    }
  } on Object {
    return null;
  }
  return null;
}

/// Copies one conversation image attachment to the OS rich clipboard using
/// `super_clipboard` and shows a confirmation toast.
Future<bool> copyConversationImageToClipboard(
  BuildContext context,
  AgentConversationImageAttachment image, {
  ClipboardImageWriter? writeClipboardImage,
}) async {
  final isChinese = LicoStrings.of(context).isChinese;
  final bytes = await resolveConversationImageBytes(context, image);
  if (bytes == null || bytes.isEmpty) {
    if (context.mounted) {
      showLicoToast(
        context,
        message: isChinese ? '无法读取图片数据' : 'Unable to read image data',
        kind: LicoToastKind.error,
      );
    }
    return false;
  }

  final mediaType = _resolveMediaType(image.mediaType, bytes);
  var copied = false;
  try {
    copied = writeClipboardImage != null
        ? await writeClipboardImage(bytes, mediaType)
        : await _writeSystemClipboardImage(bytes, mediaType);
  } on Object {
    copied = false;
  }

  if (context.mounted) {
    showLicoToast(
      context,
      message: copied
          ? (isChinese ? '已复制图片' : 'Image copied')
          : (isChinese ? '复制图片失败' : 'Failed to copy image'),
      kind: copied ? LicoToastKind.success : LicoToastKind.error,
    );
  }
  return copied;
}

/// Saves one image via native Save-As dialog, or multiple images into a chosen
/// directory, then shows a confirmation toast. Returns `false` when cancelled
/// or when no image bytes can be read.
Future<bool> saveConversationImagesAs(
  BuildContext context,
  List<AgentConversationImageAttachment> images, {
  SaveImageFilePicker? pickSaveFile,
  SaveImageDirectoryPicker? pickDirectory,
  SaveImageFileWriter? writeFile,
}) async {
  if (images.isEmpty) return false;
  final isChinese = LicoStrings.of(context).isChinese;
  final resolved = <({Uint8List bytes, String mediaType, String name})>[];
  for (final image in images) {
    final bytes = await resolveConversationImageBytes(context, image);
    if (bytes == null || bytes.isEmpty) continue;
    final mediaType = _resolveMediaType(image.mediaType, bytes);
    resolved.add((bytes: bytes, mediaType: mediaType, name: image.name));
  }
  if (resolved.isEmpty) {
    if (context.mounted) {
      showLicoToast(
        context,
        message: isChinese ? '无法读取图片数据' : 'Unable to read image data',
        kind: LicoToastKind.error,
      );
    }
    return false;
  }

  final writer = writeFile ?? _writeBytesToDisk;
  if (resolved.length == 1) {
    final item = resolved.single;
    final extension = _extensionForMediaType(item.mediaType);
    final suggestedName = _suggestedFileName(
      rawName: item.name,
      extension: extension,
      index: 1,
    );
    final targetPath = pickSaveFile != null
        ? await pickSaveFile(suggestedName, extension)
        : (await getSaveLocation(
            suggestedName: suggestedName,
            canCreateDirectories: true,
            acceptedTypeGroups: [
              XTypeGroup(label: 'Image', extensions: [extension]),
            ],
          ))?.path;
    if (targetPath == null || targetPath.trim().isEmpty) {
      return false;
    }
    try {
      await writer(targetPath, item.bytes);
    } on Object {
      if (context.mounted) {
        showLicoToast(
          context,
          message: isChinese ? '保存图片失败' : 'Failed to save image',
          kind: LicoToastKind.error,
        );
      }
      return false;
    }
    if (context.mounted) {
      showLicoToast(
        context,
        message: isChinese ? '已保存图片' : 'Image saved',
        kind: LicoToastKind.success,
      );
    }
    return true;
  }

  final directoryPath = pickDirectory != null
      ? await pickDirectory()
      : await getDirectoryPath();
  if (directoryPath == null || directoryPath.trim().isEmpty) {
    return false;
  }
  final usedNames = <String>{};
  var savedCount = 0;
  try {
    for (var index = 0; index < resolved.length; index++) {
      final item = resolved[index];
      final extension = _extensionForMediaType(item.mediaType);
      final candidate = _uniqueFileName(
        _suggestedFileName(
          rawName: item.name,
          extension: extension,
          index: index + 1,
        ),
        usedNames,
      );
      final destination = p.join(directoryPath, candidate);
      await writer(destination, item.bytes);
      savedCount += 1;
    }
  } on Object {
    if (context.mounted) {
      showLicoToast(
        context,
        message: isChinese ? '保存图片失败' : 'Failed to save images',
        kind: LicoToastKind.error,
      );
    }
    return false;
  }

  if (context.mounted && savedCount > 0) {
    showLicoToast(
      context,
      message: isChinese ? '已保存 $savedCount 张图片' : 'Saved $savedCount images',
      kind: LicoToastKind.success,
    );
  }
  return savedCount > 0;
}

Future<bool> _writeSystemClipboardImage(
  Uint8List bytes,
  String mediaType,
) async {
  final clipboard = rich_clipboard.SystemClipboard.instance;
  if (clipboard == null) return false;
  final item = rich_clipboard.DataWriterItem();
  final format = switch (mediaType) {
    'image/jpeg' => rich_clipboard.Formats.jpeg,
    'image/gif' => rich_clipboard.Formats.gif,
    'image/webp' => rich_clipboard.Formats.webp,
    _ => rich_clipboard.Formats.png,
  };
  item.add(format(bytes));
  await clipboard.write([item]);
  return true;
}

Future<void> _writeBytesToDisk(String path, Uint8List bytes) async {
  final file = File(path);
  await file.parent.create(recursive: true);
  await file.writeAsBytes(bytes, flush: true);
}

Uint8List? _decodeBase64Payload(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  final comma = trimmed.startsWith('data:') ? trimmed.indexOf(',') : -1;
  final encoded = comma >= 0 ? trimmed.substring(comma + 1) : trimmed;
  try {
    return base64Decode(encoded.trim());
  } on FormatException {
    return null;
  }
}

String _resolveMediaType(String declared, Uint8List bytes) {
  final normalized = declared.trim().toLowerCase();
  if (normalized == 'image/png' ||
      normalized == 'image/jpeg' ||
      normalized == 'image/gif' ||
      normalized == 'image/webp') {
    return normalized;
  }
  if (normalized == 'image/jpg') return 'image/jpeg';
  if (bytes.length >= 4 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47) {
    return 'image/png';
  }
  if (bytes.length >= 3 &&
      bytes[0] == 0xFF &&
      bytes[1] == 0xD8 &&
      bytes[2] == 0xFF) {
    return 'image/jpeg';
  }
  if (bytes.length >= 4 &&
      bytes[0] == 0x47 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x38) {
    return 'image/gif';
  }
  if (bytes.length >= 12 &&
      bytes[0] == 0x52 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x46 &&
      bytes[8] == 0x57 &&
      bytes[9] == 0x45 &&
      bytes[10] == 0x42 &&
      bytes[11] == 0x50) {
    return 'image/webp';
  }
  return 'image/png';
}

String _extensionForMediaType(String mediaType) => switch (mediaType) {
  'image/jpeg' => 'jpg',
  'image/gif' => 'gif',
  'image/webp' => 'webp',
  _ => 'png',
};

String _suggestedFileName({
  required String rawName,
  required String extension,
  required int index,
}) {
  final base = p
      .basename(rawName.trim())
      .replaceAll(RegExp(r'[\\/:*?"<>|]'), '_')
      .trim();
  if (base.isEmpty || base == '.' || base == '..') {
    return 'lico-image-$index.$extension';
  }
  final currentExt = p.extension(base).toLowerCase();
  if (currentExt.isEmpty) {
    return '$base.$extension';
  }
  return base;
}

String _uniqueFileName(String candidate, Set<String> usedNames) {
  if (usedNames.add(candidate.toLowerCase())) return candidate;
  final ext = p.extension(candidate);
  final stem = ext.isEmpty
      ? candidate
      : candidate.substring(0, candidate.length - ext.length);
  for (var suffix = 2; ; suffix++) {
    final next = '$stem-$suffix$ext';
    if (usedNames.add(next.toLowerCase())) return next;
  }
}
