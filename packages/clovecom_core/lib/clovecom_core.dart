/// CloveCOM 纯 Dart 核心包公开入口（零 Flutter SDK 依赖）。
library;
export 'shared/binary/binary.dart';
export 'shared/checksum/crc32_combine.dart';
export 'shared/checksum/crc_calculator.dart';
export 'shared/checksum/crc_params.dart';
export 'shared/l10n/core_message.dart';
export 'shared/platform/app_data_directory.dart';
export 'shared/platform/configuration_file.dart';
export 'shared/platform/file_lock.dart';
export 'shared/platform/observable.dart';
export 'shared/platform/terminal_session.dart';
export 'shared/scripting/lua_script_contract.dart';
export 'shared/transport/comm_gateway.dart';
export 'shared/transport/connection_definition.dart';
export 'shared/transport/connections.dart';
export 'shared/transport/lua_source.dart';
export 'shared/transport/recording.dart';

export 'features/communication/communication.dart';
export 'features/lua/lua.dart';
export 'features/protocol_editor/protocol_editor.dart';
