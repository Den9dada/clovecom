import '../../../shared/scripting/lua_script_contract.dart';
import '../domain/interaction_protocol.dart';

/// 通用 Lua 脚本的编辑草稿，支持脏态追踪与仅语法校验状态。
class LuaGeneralDraft {
  LuaGeneralDraft(
    LuaScriptRecord saved, {
    required this.onChanged,
    bool isNew = false,
  }) : id = saved.id,
       _savedName = saved.name,
       _savedSource = saved.source,
       _name = saved.name,
       _source = saved.source,
       _isNew = isNew;

  final String id;
  final void Function() onChanged;

  String _savedName;
  String _savedSource;
  String _name;
  String _source;
  bool _isNew;
  bool _validating = false;
  int _validationSerial = 0;
  List<ScriptDiagnostic> _diagnostics = const [];

  String get name => _name;
  String get source => _source;
  bool get isNew => _isNew;
  bool get isDirty => _isNew || _name != _savedName || _source != _savedSource;
  bool get validating => _validating;
  List<ScriptDiagnostic> get diagnostics => _diagnostics;
  bool get hasSyntaxErrors => _diagnostics.isNotEmpty;

  void setSource(String value) {
    if (_source == value) return;
    _source = value;
    _diagnostics = const [];
    onChanged();
  }

  void rename(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty || _name == trimmed) return;
    _name = trimmed;
    onChanged();
  }

  int beginValidation() {
    _validating = true;
    onChanged();
    return ++_validationSerial;
  }

  bool finishValidation(int serial, List<ScriptDiagnostic> diagnostics) {
    if (serial != _validationSerial) return false;
    _validating = false;
    _diagnostics = List.unmodifiable(diagnostics);
    onChanged();
    return true;
  }

  void markSaved(LuaScriptRecord saved) {
    _isNew = false;
    _savedName = saved.name;
    _savedSource = saved.source;
    _name = saved.name;
    _source = saved.source;
    onChanged();
  }

  LuaScriptRecord toRecord() => LuaScriptRecord(
    id: id,
    name: _name,
    category: LuaScriptCategory.general,
    source: _source,
  );
}
