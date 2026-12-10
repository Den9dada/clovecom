import 'package:material_ui/material_ui.dart';

import 'package:clovecom_core/features/protocol_editor/application/drafts.dart';
import '../protocol_editor.dart';
import '../../../shared/design_system/desktop_theme.dart';
import '../../../shared/design_system/theme/app_design_tokens.dart';
import '../../../shared/design_system/widgets/ds_toast.dart';
import '../../../shared/design_system/widgets/ds_widgets.dart';

class ProtocolBinaryPreview extends StatelessWidget {
  const ProtocolBinaryPreview({super.key, required this.draft});

  final ProtocolDraft draft;
  @override
  Widget build(BuildContext context) {
    final preview = draft.preview;
    return Container(
      color: Theme.of(context).colorScheme.surface,
      padding: const EdgeInsets.all(TraeWorkSpacers.s12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 200,
            child: DsSelect<bool>(
              value: draft.testSelectedOnly,
              items: const [
                DropdownMenuItem(value: false, child: Text('整份协议混合测试')),
                DropdownMenuItem(value: true, child: Text('所选消息类型测试')),
              ],
              onChanged: (value) {
                if (value != null) draft.testSelectedOnly = value;
              },
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text(
                'Hex 测试',
                style: traeworkText(
                  size: TraeWorkFontSizes.bodySm,
                  weight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: TraeWorkSpacers.s12),
              Expanded(
                child: DsInput(
                  initialValue: draft.inputHex,
                  placeholder: '55 AA 00 19 12 34 56 78 ...',
                  expand: true,
                  mono: true,
                  onChanged: (value) => draft.inputHex = value,
                ),
              ),
              const SizedBox(width: TraeWorkSpacers.s8),
              DsButton(
                label: '测试解析',
                variant: DsButtonVariant.secondary,
                size: DsButtonSize.sm,
                onPressed:
                    draft.inputHex.isEmpty ||
                        (draft.testSelectedOnly
                                ? draft.validateSelected()
                                : draft.validate())
                            .isNotEmpty
                    ? null
                    : () {
                        try {
                          draft.testHex(
                            draft.inputHex,
                            selectedOnly: draft.testSelectedOnly,
                          );
                        } catch (error) {
                          _showSnack(error.toString());
                        }
                      },
              ),
              const SizedBox(width: TraeWorkSpacers.s8),
              DsButton(
                label: '生成样例',
                variant: DsButtonVariant.secondary,
                size: DsButtonSize.sm,
                onPressed: draft.refreshSample,
              ),
            ],
          ),
          const SizedBox(height: TraeWorkSpacers.s12),
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(AppSpacing.s12),
              decoration: BoxDecoration(
                color: context.tokens.code.background,
                borderRadius: AppRadius.lgBorder,
                border: Border.all(color: context.tokens.borderSubtle),
              ),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '样例帧：',
                      style: traeworkMono(
                        size: TraeWorkFontSizes.bodySm,
                        color: context.tokens.textMuted,
                      ),
                    ),
                    const SizedBox(height: TraeWorkSpacers.s4),
                    Text(
                      draft.sampleHex,
                      style: traeworkMono(
                        size: TraeWorkFontSizes.bodySm,
                        color: context.tokens.code.number,
                      ),
                    ),
                    if (preview != null) ...[
                      const SizedBox(height: TraeWorkSpacers.s16),
                      Text(
                        '解析结果：${preview.succeeded ? "成功（${preview.frames.length} 帧）" : "失败（${preview.errorCount} 错误）"}',
                        style: traeworkMono(
                          size: TraeWorkFontSizes.bodySm,
                          color: preview.succeeded
                              ? context.tokens.statusSuccess
                              : context.tokens.statusError,
                        ),
                      ),
                      if (preview.errors.isNotEmpty) ...[
                        const SizedBox(height: TraeWorkSpacers.s4),
                        for (final error in preview.errors.take(8))
                          Text(
                            error,
                            style: traeworkMono(
                              size: TraeWorkFontSizes.bodyXs,
                              color: context.tokens.statusError,
                            ),
                          ),
                      ],
                      for (var i = 0; i < preview.frames.length; i++) ...[
                        const SizedBox(height: 12),
                        Text(
                          '第 ${i + 1} 帧 · ${preview.frames[i].messageTypeName} · ${preview.frames[i].bytes.length} 字节',
                          style: traeworkMono(
                            size: TraeWorkFontSizes.bodyMd,
                            color: context.tokens.code.function,
                            weight: FontWeight.w600,
                          ),
                        ),
                        for (final entry in preview.frames[i].values.entries)
                          Text(
                            '${entry.key}=${entry.value}',
                            style: traeworkMono(
                              size: TraeWorkFontSizes.bodyMd,
                              color: context.tokens.code.plain,
                            ),
                          ),
                        if (preview.frames[i].layout != null) ...[
                          for (final rule
                              in preview
                                      .frames[i]
                                      .messageType
                                      ?.lengthCoverages ??
                                  <LengthCoverage>[])
                            Text(
                              '${rule.lengthField}=${preview.frames[i].layout!.lengthValues[rule.lengthField]} · ${rule.startField} → ${rule.endField} · ${rule.derivedField.isEmpty ? '全部定长' : '${rule.derivedField}=${preview.frames[i].layout!.sizes[rule.derivedField]}B'}',
                              style: traeworkMono(
                                size: TraeWorkFontSizes.bodyMd,
                                color: context.tokens.code.plain,
                              ),
                            ),
                          for (final entry
                              in preview.frames[i].layout!.offsets.entries)
                            Text(
                              '${entry.key}：偏移 ${entry.value}，长度 ${preview.frames[i].layout!.sizes[entry.key]}B，值 ${preview.frames[i].values[entry.key] ?? '跳过'}',
                              style: traeworkMono(
                                size: TraeWorkFontSizes.bodySm,
                                color: context.tokens.textSecondary,
                              ),
                            ),
                        ],
                      ],
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showSnack(String message) => showDsToast(message);
}
