import 'package:material_ui/material_ui.dart';

import 'package:clovecom_core/features/protocol_editor/application/drafts.dart';
import '../protocol_editor.dart';
import '../../../shared/design_system/desktop_theme.dart';
import '../../../shared/design_system/theme/app_design_tokens.dart';
import '../../../shared/design_system/widgets/ds_toast.dart';
import '../../../shared/design_system/widgets/ds_widgets.dart';
import '../../../shared/design_system/widgets/desktop_scroll.dart';

class ProtocolFieldLibrary extends StatefulWidget {
  const ProtocolFieldLibrary({
    super.key,
    required this.draft,
    required this.collapsed,
    required this.onToggle,
  });
  final ProtocolDraft? draft;
  final bool collapsed;
  final VoidCallback onToggle;

  @override
  State<ProtocolFieldLibrary> createState() => _ProtocolFieldLibraryState();
}

class _ProtocolFieldLibraryState extends State<ProtocolFieldLibrary> {
  final _fieldScroll = ScrollController();
  bool _hasBefore = false;
  bool _hasAfter = false;

  @override
  void initState() {
    super.initState();
    _fieldScroll.addListener(_updateHints);
  }

  void _updateHints() {
    if (_fieldScroll.hasClients && _fieldScroll.position.hasContentDimensions) {
      _setHints(_fieldScroll.position);
    }
  }

  void _setHints(ScrollMetrics metrics) {
    if (metrics.axis != Axis.horizontal) return;
    final before = metrics.extentBefore > 0.5;
    final after = metrics.extentAfter > 0.5;
    if (before == _hasBefore && after == _hasAfter) return;
    setState(() {
      _hasBefore = before;
      _hasAfter = after;
    });
  }

  @override
  void dispose() {
    _fieldScroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      key: const ValueKey('protocol-field-library'),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      child: Stack(
        children: [
          if (widget.collapsed)
            const SizedBox(height: 16, width: double.infinity)
          else
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
                    child: Row(
                      children: [
                        Text(
                          '字段库',
                          style: traeworkText(
                            size: TraeWorkFontSizes.bodyMd,
                            weight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            '点击字段添加到当前消息',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: traeworkText(
                              size: TraeWorkFontSizes.bodySm,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  _fieldRows(),
                ],
              ),
            ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Center(
              child: Opacity(
                opacity: 0.6,
                child: Tooltip(
                  message: widget.collapsed ? '展开字段库' : '折叠字段库',
                  child: SizedBox(
                    width: 56,
                    height: 16,
                    child: Material(
                      color: context.tokens.bgElevated,
                      elevation: 2,
                      shadowColor: context.tokens.shadowColor,
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(AppRadius.lg),
                      ),
                      child: DsInteraction(
                        key: const ValueKey('field-library-toggle'),
                        onTap: widget.onToggle,
                        child: Icon(
                          widget.collapsed
                              ? Icons.expand_more
                              : Icons.expand_less,
                          size: 18,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _fieldRows() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 72,
          child: Column(
            children: [
              for (final title in ['基础类型', '协议字段'])
                SizedBox(
                  height: 40,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      title,
                      style: traeworkText(
                        size: TraeWorkFontSizes.bodySm,
                        color: context.tokens.textMuted,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: Stack(
            children: [
              NotificationListener<ScrollNotification>(
                onNotification: (notification) {
                  _updateHints();
                  return false;
                },
                child: NotificationListener<ScrollMetricsNotification>(
                  onNotification: (notification) {
                    _updateHints();
                    return false;
                  },
                  child: KeyedSubtree(
                    key: const PageStorageKey('field-library-offset'),
                    child: DesktopHScroll(
                      key: const ValueKey('field-library-scroll'),
                      controller: _fieldScroll,
                      wheelRequiresModifier: false,
                      showScrollbar: false,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final items in [_basicTypes, _protocolFields])
                            SizedBox(
                              height: 40,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  for (final item in items) _buildItem(item),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (_hasBefore) _overflowHint(left: true),
              if (_hasAfter) _overflowHint(left: false),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _overflowHint({required bool left}) => Positioned(
    left: left ? 0 : null,
    right: left ? null : 0,
    top: 0,
    bottom: 0,
    child: IgnorePointer(
      child: Container(
        key: ValueKey(
          left ? 'field-library-more-left' : 'field-library-more-right',
        ),
        width: 32,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: left ? Alignment.centerLeft : Alignment.centerRight,
            end: left ? Alignment.centerRight : Alignment.centerLeft,
            colors: [
              Theme.of(context).colorScheme.surfaceContainerLow,
              Theme.of(context).colorScheme.surfaceContainerLow
                  .withValues(alpha: 0),
            ],
          ),
        ),
        child: Align(
          alignment: left ? Alignment.centerLeft : Alignment.centerRight,
          child: Icon(
            left ? Icons.chevron_left : Icons.chevron_right,
            color: Theme.of(context).colorScheme.primary,
            size: 20,
          ),
        ),
      ),
    ),
  );

  Widget _buildItem(_LibraryItem item) {
    return SizedBox(
      width: item.type == 'message-type' ? 160 : 128,
      height: 36,
      child: Tooltip(
        message: item.attributes,
        waitDuration: const Duration(milliseconds: 400),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: DsInteraction(
            variant: DsInteractionVariant.secondary,
            key: ValueKey('library-item-${item.type}'),
            onTap: widget.draft == null || widget.draft!.messageCount == 0
                ? null
                : () {
                    final draft = widget.draft!;
                    try {
                      final field = item.toField();
                      var name = field.name;
                      var suffix = 2;
                      while (List.generate(
                        draft.fieldCount,
                        (i) => draft.field(i)['name'],
                      ).contains(name)) {
                        name = '${field.name}_${suffix++}';
                      }
                      draft.addConfiguredField(
                        ProtocolField.fromJson({
                          ...field.toJson(),
                          'name': name,
                        }),
                      );
                    } catch (error) {
                      showDsToast('字段添加失败：$error');
                    }
                  },
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: TraeWorkSpacers.s8,
                vertical: TraeWorkSpacers.s6,
              ),

              child: Row(
                children: [
                  Icon(
                    item.icon,
                    size: 14,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: TraeWorkSpacers.s6),
                  Expanded(
                    child: Text(
                      item.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: traeworkText(
                        size: TraeWorkFontSizes.bodySm,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                  ),
                  Icon(
                    Icons.add,
                    size: 12,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<_LibraryItem> get _basicTypes => const [
    _LibraryItem(label: 'Header', icon: Icons.first_page, type: 'header'),
    _LibraryItem(label: 'Tail', icon: Icons.last_page, type: 'tail'),
    _LibraryItem(label: 'U8', icon: Icons.data_array, type: 'u8'),
    _LibraryItem(label: 'U16', icon: Icons.data_array, type: 'u16'),
    _LibraryItem(label: 'U32', icon: Icons.data_array, type: 'u32'),
    _LibraryItem(label: 'Float', icon: Icons.numbers, type: 'float'),
    _LibraryItem(label: 'Double', icon: Icons.numbers, type: 'double'),
    _LibraryItem(label: 'Length', icon: Icons.straighten, type: 'length'),
    _LibraryItem(label: 'Checksum', icon: Icons.verified, type: 'checksum'),
    _LibraryItem(label: 'Skip', icon: Icons.block, type: 'skip'),
  ];

  List<_LibraryItem> get _protocolFields => const [
    _LibraryItem(label: 'Tag ID', icon: Icons.tag, type: 'tag-id'),
    _LibraryItem(
      label: 'Anchor ID',
      icon: Icons.access_time,
      type: 'anchor-id',
    ),
    _LibraryItem(label: 'X', icon: Icons.align_horizontal_left, type: 'x'),
    _LibraryItem(label: 'Y', icon: Icons.align_horizontal_right, type: 'y'),
    _LibraryItem(label: 'Z', icon: Icons.height, type: 'z'),
    _LibraryItem(label: 'Angle', icon: Icons.rotate_right, type: 'angle'),
    _LibraryItem(label: 'Distance', icon: Icons.straighten, type: 'distance'),
    _LibraryItem(label: 'Timestamp', icon: Icons.schedule, type: 'timestamp'),
    _LibraryItem(label: 'Slot', icon: Icons.grid_on, type: 'slot'),
    _LibraryItem(
      label: 'Message Type',
      icon: Icons.category,
      type: 'message-type',
    ),
  ];
}

class _LibraryItem {
  const _LibraryItem({
    required this.label,
    required this.icon,
    required this.type,
  });

  final String label;
  final IconData icon;
  final String type;

  String? get semantic => switch (type) {
    'tag-id' => 'tagId',
    'anchor-id' => 'anchorId',
    'timestamp' => 'timestamp',
    'slot' => 'slot',
    'message-type' => 'messageType',
    'x' || 'y' || 'z' || 'angle' || 'distance' => type,
    _ => null,
  };

  String get attributes {
    final field = toField();
    final role = switch (field.role) {
      FieldRole.header => '帧头',
      FieldRole.frameId => '帧标识',
      FieldRole.length => '长度',
      FieldRole.data => '数据',
      FieldRole.checksum => '校验',
      FieldRole.tail => '帧尾',
      FieldRole.skip => '跳过',
    };
    final dataType = switch (field.type) {
      FieldType.uint => '无符号整数',
      FieldType.sint => '有符号整数',
      FieldType.float => '浮点数',
      FieldType.bytes => '字节数据',
    };
    final fixed = field.fixed
        ?.map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase())
        .join(' ');
    return [
      '$label 字段属性',
      '默认名称：${field.name}',
      '角色：$role',
      '数据类型：$dataType',
      '长度：${field.size} 字节',
      if (field.type != FieldType.bytes) ...[
        '字节序：${field.littleEndian ? '小端' : '大端'}',
        '缩放：${field.scale}，偏移：${field.bias}',
      ],
      if (fixed != null) '固定字节：$fixed',
      '定位方式：${field.fromEnd ? '从帧末尾定位' : '按字段顺序定位'}',
      if (semantic != null) '领域映射：$semantic',
    ].join('\n');
  }

  ProtocolField toField() {
    switch (type) {
      case 'header':
        return ProtocolField(
          name: 'header',
          size: 2,
          role: FieldRole.header,
          type: FieldType.bytes,
          fixed: [0x55, 0xaa],
        );
      case 'tail':
        return ProtocolField(
          name: 'tail',
          size: 2,
          role: FieldRole.tail,
          type: FieldType.bytes,
          fromEnd: true,
          fixed: [0x0d, 0x0a],
        );
      case 'u8':
        return ProtocolField(name: 'u8', size: 1);
      case 'u16':
        return ProtocolField(name: 'u16', size: 2);
      case 'u32':
        return ProtocolField(name: 'u32', size: 4);
      case 'float':
        return ProtocolField(name: 'float', size: 4, type: FieldType.float);
      case 'double':
        return ProtocolField(name: 'double', size: 8, type: FieldType.float);
      case 'length':
        return ProtocolField(name: 'length', size: 1, role: FieldRole.length);
      case 'checksum':
        return ProtocolField(
          name: 'checksum',
          size: 1,
          role: FieldRole.checksum,
        );
      case 'skip':
        return ProtocolField(name: 'skip', size: 1, role: FieldRole.skip);
      case 'tag-id':
        return ProtocolField(name: 'tagId', size: 4);
      case 'anchor-id':
        return ProtocolField(name: 'anchorId', size: 4);
      case 'x':
        return ProtocolField(name: 'x', size: 4, type: FieldType.float);
      case 'y':
        return ProtocolField(name: 'y', size: 4, type: FieldType.float);
      case 'z':
        return ProtocolField(name: 'z', size: 4, type: FieldType.float);
      case 'angle':
        return ProtocolField(name: 'angle', size: 4, type: FieldType.float);
      case 'distance':
        return ProtocolField(name: 'distance', size: 4, type: FieldType.float);
      case 'timestamp':
        return ProtocolField(name: 'timestamp', size: 4);
      case 'slot':
        return ProtocolField(name: 'slot', size: 2);
      case 'message-type':
        return ProtocolField(name: 'messageType', size: 1);
      default:
        return ProtocolField(name: type, size: 1);
    }
  }
}
