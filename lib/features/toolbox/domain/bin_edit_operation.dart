import '../../../shared/l10n/l10n.dart';

enum BinEditOperationType { insert, replace, delete, splice }

class BinEditOperation {
  const BinEditOperation({
    required this.type,
    required this.address,
    required this.length,
    required this.deltaBytes,
  });

  final BinEditOperationType type;
  final int address;
  final int length;
  final List<int> deltaBytes;

  String get label {
    final isZh = AppL10n.isZh;
    return switch (type) {
      BinEditOperationType.insert => isZh ? '插入' : 'Insert',
      BinEditOperationType.replace => isZh ? '修改' : 'Edit',
      BinEditOperationType.delete => isZh ? '删除' : 'Delete',
      BinEditOperationType.splice => isZh ? '替换' : 'Replace',
    };
  }
}
