import 'package:licoup/src/platform/native_client/native_cli_ports.dart';
import 'package:licoup/src/platform/native_client/native_conversation_command_policy.dart';

/// Chooses the persistent transport without exposing transport details to
/// command builders or the public service facade.
class NativeCommandRouter implements NativeCommandExecutor {
  const NativeCommandRouter({
    required this._oneShotExecutor,
    required this._stdioRpcTransport,
    required this._persistentStdioRpcEnabled,
  });

  final NativeCommandExecutor _oneShotExecutor;
  final NativeStdioRpcTransport _stdioRpcTransport;
  final bool _persistentStdioRpcEnabled;

  @override
  Future<Map<String, dynamic>> execute(List<String> arguments) {
    if (nativeCliTargetsConversation(arguments)) {
      return Future.error(
        const LicoClientRpcException('conversation_port_required'),
      );
    }
    if (nativeCliTargetsIsolatedDomain(arguments)) {
      return _oneShotExecutor.execute(arguments);
    }
    if (_persistentStdioRpcEnabled) {
      return _stdioRpcTransport.execute(arguments);
    }
    return _oneShotExecutor.execute(arguments);
  }
}
