import 'package:clovecom_core/features/protocol_editor/application/drafts.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/fluent/fluent.dart';
import '../../../shared/platform/core_listenable_bridge.dart';
import '../protocol_editor.dart';

class ProtocolBinaryPreview extends StatelessWidget {
  const ProtocolBinaryPreview({super.key, required this.draft});

  final ProtocolDraft draft;

  @override
  Widget build(BuildContext context) {
    return CoreListenableBuilder(
      listenable: draft.previewChanges,
      builder: (context, _) => _buildContent(context),
    );
  }

  Widget _buildContent(BuildContext context) {
    final preview = draft.preview;
    final tokens = context.tokens;
    return ColoredBox(
      color: tokens.bgPanel,
      child: Padding(
        padding: const EdgeInsets.all(FluentSpacing.s12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 200,
              child: FluentComboBox<bool>(
                value: draft.testSelectedOnly,
                expand: true,
                items: const [
                  FluentComboItem(value: false, label: '整份协议混合测试'),
                  FluentComboItem(value: true, label: '所选消息类型测试'),
                ],
                onChanged: (value) => draft.testSelectedOnly = value,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Text(
                  'Hex 测试',
                  style: fluentText(
                    size: FluentFontSizes.bodySm,
                    weight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: FluentSpacing.s12),
                Expanded(
                  child: FluentTextBox(
                    initialValue: draft.inputHex,
                    placeholder: '55 AA 00 19 12 34 56 78 ...',
                    expand: true,
                    mono: true,
                    onChanged: (value) => draft.inputHex = value,
                  ),
                ),
                const SizedBox(width: FluentSpacing.s8),
                FluentButton(
                  label: '测试解析',
                  variant: FluentButtonVariant.standard,
                  size: FluentButtonSize.sm,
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
                            showFluentToast(
                              error.toString(),
                              kind: FluentToastKind.error,
                            );
                          }
                        },
                ),
                const SizedBox(width: FluentSpacing.s8),
                FluentButton(
                  label: '生成样例',
                  variant: FluentButtonVariant.standard,
                  size: FluentButtonSize.sm,
                  onPressed: draft.refreshSample,
                ),
              ],
            ),
            const SizedBox(height: FluentSpacing.s12),
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(FluentSpacing.s12),
                decoration: BoxDecoration(
                  color: tokens.code.background,
                  borderRadius: FluentRadius.overlayBorder,
                  border: Border.all(color: tokens.borderSubtle),
                ),
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '样例帧：',
                        style: fluentMono(
                          size: FluentFontSizes.bodySm,
                          color: tokens.textMuted,
                        ),
                      ),
                      const SizedBox(height: FluentSpacing.s4),
                      Text(
                        draft.sampleHex,
                        style: fluentMono(
                          size: FluentFontSizes.bodySm,
                          color: tokens.code.number,
                        ),
                      ),
                      if (preview != null) ...[
                        const SizedBox(height: FluentSpacing.s16),
                        Text(
                          '解析结果：${preview.succeeded ? "成功（${preview.frames.length} 帧）" : "失败（${preview.errorCount} 错误）"}',
                          style: fluentMono(
                            size: FluentFontSizes.bodySm,
                            color: preview.succeeded
                                ? tokens.statusSuccess
                                : tokens.statusError,
                          ),
                        ),
                        if (preview.errors.isNotEmpty) ...[
                          const SizedBox(height: FluentSpacing.s4),
                          for (final error in preview.errors.take(8))
                            Text(
                              error,
                              style: fluentMono(
                                size: FluentFontSizes.bodyXs,
                                color: tokens.statusError,
                              ),
                            ),
                        ],
                        for (var i = 0; i < preview.frames.length; i++) ...[
                          const SizedBox(height: 12),
                          Text(
                            '第 ${i + 1} 帧 · ${preview.frames[i].messageTypeName} · ${preview.frames[i].bytes.length} 字节',
                            style: fluentMono(
                              size: FluentFontSizes.bodyMd,
                              color: tokens.code.function,
                              weight: FontWeight.w600,
                            ),
                          ),
                          for (final entry in preview.frames[i].values.entries)
                            Text(
                              '${entry.key}=${entry.value}',
                              style: fluentMono(
                                size: FluentFontSizes.bodyMd,
                                color: tokens.code.plain,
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
                                style: fluentMono(
                                  size: FluentFontSizes.bodyMd,
                                  color: tokens.code.plain,
                                ),
                              ),
                            for (final entry
                                in preview.frames[i].layout!.offsets.entries)
                              Text(
                                '${entry.key}：偏移 ${entry.value}，长度 ${preview.frames[i].layout!.sizes[entry.key]}B，值 ${preview.frames[i].values[entry.key] ?? '跳过'}',
                                style: fluentMono(
                                  size: FluentFontSizes.bodySm,
                                  color: tokens.textSecondary,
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
      ),
    );
  }
}
