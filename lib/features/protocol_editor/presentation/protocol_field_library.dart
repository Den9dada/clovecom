import 'package:clovecom_core/features/protocol_editor/application/drafts.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/fluent/fluent.dart';
import '../../../shared/l10n/l10n.dart';
import '../../../shared/workbench/window_chrome_insets.dart';
import '../protocol_editor.dart';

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
    final tokens = context.tokens;
    final chrome = WindowChromeInsets.of(context);
    return Container(
      key: const ValueKey('protocol-field-library'),
      decoration: BoxDecoration(
        color: tokens.bgSidebar,
        border: Border(bottom: BorderSide(color: tokens.borderSubtle)),
      ),
      child: Stack(
        children: [
          if (widget.collapsed)
            SizedBox(
              height: chrome.topBarHeight > 0 ? chrome.topBarHeight : 16,
              width: double.infinity,
              child: const WindowDragArea(),
            )
          else
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Column(
                children: [
                  Container(
                    constraints: BoxConstraints(
                      minHeight: chrome.topBarHeight > 0
                          ? chrome.topBarHeight
                          : 0,
                    ),
                    child: Stack(
                      children: [
                        const Positioned.fill(child: WindowDragArea()),
                        Padding(
                          padding: EdgeInsets.fromLTRB(
                            12 + chrome.leadingInset,
                            6,
                            12 + chrome.trailingInset,
                            4,
                          ),
                          child: Row(
                            children: [
                              Text(
                                context.l10n.protocolFieldLibraryTitle,
                                style: fluentText(
                                  size: FluentFontSizes.bodyMd,
                                  weight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  context.l10n.protocolFieldLibraryHint,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: fluentText(
                                    size: FluentFontSizes.bodySm,
                                    color: tokens.textSecondary,
                                  ),
                                ),
                              ),
                            ],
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
                opacity: 0.72,
                child: FluentTooltip(
                  message: widget.collapsed
                      ? context.l10n.protocolFieldLibraryExpand
                      : context.l10n.protocolFieldLibraryCollapse,
                  child: SizedBox(
                    width: 56,
                    height: 16,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: tokens.bgElevated,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(FluentRadius.overlay),
                        ),
                        border: Border.all(color: tokens.borderSubtle),
                        boxShadow: [
                          BoxShadow(
                            color: tokens.shadowColor,
                            blurRadius: 4,
                            offset: const Offset(0, -1),
                          ),
                        ],
                      ),
                      child: FluentInteraction(
                        key: const ValueKey('field-library-toggle'),
                        showBorder: false,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(FluentRadius.overlay),
                        ),
                        onTap: widget.onToggle,
                        child: Icon(
                          widget.collapsed
                              ? FluentAppIcons.chevronDown
                              : FluentAppIcons.chevronUp,
                          size: 14,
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
              for (final title in [
                context.l10n.protocolFieldGroupBasic,
                context.l10n.protocolFieldGroupProtocol,
              ])
                SizedBox(
                  height: 40,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      title,
                      style: fluentText(
                        size: FluentFontSizes.bodySm,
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

  Widget _overflowHint({required bool left}) {
    final tokens = context.tokens;
    return Positioned(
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
                tokens.bgSidebar,
                tokens.bgSidebar.withValues(alpha: 0),
              ],
            ),
          ),
          child: Align(
            alignment: left ? Alignment.centerLeft : Alignment.centerRight,
            child: Icon(
              left ? FluentAppIcons.chevronLeft : FluentAppIcons.chevronRight,
              color: tokens.accentPrimary,
              size: 16,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildItem(_LibraryItem item) {
    final tokens = context.tokens;
    return SizedBox(
      width: item.type == 'message-type' ? 160 : 128,
      height: 36,
      child: FluentTooltip(
        message: item.attributes(context.l10n),
        waitDuration: const Duration(milliseconds: 400),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: FluentInteraction(
            variant: FluentInteractionVariant.standard,
            key: ValueKey('library-item-${item.type}'),
            padding: const EdgeInsets.symmetric(
              horizontal: FluentSpacing.s8,
              vertical: FluentSpacing.s6,
            ),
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
                      showFluentToast(
                        context.l10n.protocolFieldAddFailed(
                          localizeCoreError(context, error),
                        ),
                        kind: FluentToastKind.error,
                      );
                    }
                  },
            child: Row(
              children: [
                Icon(item.icon, size: 14, color: tokens.textSecondary),
                const SizedBox(width: FluentSpacing.s6),
                Expanded(
                  child: Text(
                    item.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: fluentText(
                      size: FluentFontSizes.bodySm,
                      color: tokens.textPrimary,
                    ),
                  ),
                ),
                Icon(
                  FluentAppIcons.add,
                  size: 12,
                  color: tokens.textSecondary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<_LibraryItem> get _basicTypes => const [
    _LibraryItem(
      label: 'Header',
      icon: FluentAppIcons.firstPage,
      type: 'header',
    ),
    _LibraryItem(label: 'Tail', icon: FluentAppIcons.lastPage, type: 'tail'),
    _LibraryItem(label: 'U8', icon: FluentAppIcons.dataArray, type: 'u8'),
    _LibraryItem(label: 'U16', icon: FluentAppIcons.dataArray, type: 'u16'),
    _LibraryItem(label: 'U32', icon: FluentAppIcons.dataArray, type: 'u32'),
    _LibraryItem(label: 'Float', icon: FluentAppIcons.numbers, type: 'float'),
    _LibraryItem(label: 'Double', icon: FluentAppIcons.numbers, type: 'double'),
    _LibraryItem(label: 'Length', icon: FluentAppIcons.ruler, type: 'length'),
    _LibraryItem(
      label: 'Checksum',
      icon: FluentAppIcons.verified,
      type: 'checksum',
    ),
    _LibraryItem(label: 'Skip', icon: FluentAppIcons.block, type: 'skip'),
  ];

  List<_LibraryItem> get _protocolFields => const [
    _LibraryItem(label: 'Tag ID', icon: FluentAppIcons.tag, type: 'tag-id'),
    _LibraryItem(
      label: 'Anchor ID',
      icon: FluentAppIcons.clock,
      type: 'anchor-id',
    ),
    _LibraryItem(label: 'X', icon: FluentAppIcons.alignLeft, type: 'x'),
    _LibraryItem(label: 'Y', icon: FluentAppIcons.alignRight, type: 'y'),
    _LibraryItem(label: 'Z', icon: FluentAppIcons.height, type: 'z'),
    _LibraryItem(
      label: 'Angle',
      icon: FluentAppIcons.rotateRight,
      type: 'angle',
    ),
    _LibraryItem(
      label: 'Distance',
      icon: FluentAppIcons.ruler,
      type: 'distance',
    ),
    _LibraryItem(
      label: 'Timestamp',
      icon: FluentAppIcons.history,
      type: 'timestamp',
    ),
    _LibraryItem(label: 'Slot', icon: FluentAppIcons.grid, type: 'slot'),
    _LibraryItem(
      label: 'Message Type',
      icon: FluentAppIcons.shapes,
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

  String attributes(AppLocalizations l10n) {
    final field = toField();
    final role = switch (field.role) {
      FieldRole.header => l10n.protocolRoleHeader,
      FieldRole.frameId => l10n.protocolRoleFrameId,
      FieldRole.length => l10n.protocolRoleLength,
      FieldRole.data => l10n.protocolRoleData,
      FieldRole.checksum => l10n.protocolRoleChecksum,
      FieldRole.tail => l10n.protocolRoleTail,
      FieldRole.skip => l10n.protocolRoleSkip,
    };
    final dataType = switch (field.type) {
      FieldType.uint => l10n.protocolTypeUint,
      FieldType.sint => l10n.protocolTypeSint,
      FieldType.float => l10n.protocolTypeFloat,
      FieldType.bytes => l10n.protocolTypeBytes,
    };
    final fixed = field.fixed
        ?.map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase())
        .join(' ');
    return [
      l10n.protocolFieldAttrHeader(label),
      l10n.protocolFieldDefaultName(field.name),
      l10n.protocolFieldRoleValue(role),
      l10n.protocolFieldDataTypeValue(dataType),
      l10n.protocolFieldSizeValue(field.size),
      if (field.type != FieldType.bytes) ...[
        l10n.protocolFieldEndianValue(
          field.littleEndian
              ? l10n.protocolEndianLittle
              : l10n.protocolEndianBig,
        ),
        l10n.protocolFieldScaleBiasValue('${field.scale}', '${field.bias}'),
      ],
      if (fixed != null) l10n.protocolFieldFixedBytesValue(fixed),
      l10n.protocolFieldPositionValue(
        field.fromEnd
            ? l10n.protocolPositionFromEnd
            : l10n.protocolPositionSequential,
      ),
      if (semantic != null) l10n.protocolFieldSemanticValue(semantic!),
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
