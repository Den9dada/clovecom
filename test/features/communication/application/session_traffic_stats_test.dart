import 'dart:io';

import 'package:clovecom/features/communication/application/session_traffic_export.dart';
import 'package:clovecom/features/communication/application/session_traffic_stats.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SessionTrafficStats', () {
    test('同秒高频累加、跨秒落桶与峰值汇总计算准确', () {
      final stats = SessionTrafficStats();
      expect(stats.hasData, isFalse);
      expect(stats.summary().hasData, isFalse);

      final t0 = DateTime.utc(2026, 12, 29, 10, 0, 0);
      stats.recordRx(100, t0);
      stats.recordRx(250, t0.add(const Duration(milliseconds: 200)));
      stats.recordTx(80, t0.add(const Duration(milliseconds: 500)));

      final t2 = t0.add(const Duration(seconds: 2));
      stats.recordRx(1024, t2);
      stats.recordTx(512, t2);

      expect(stats.hasData, isTrue);
      expect(stats.bucketCount, 2);
      expect(stats.totalRxBytes, 1374);
      expect(stats.totalTxBytes, 592);
      expect(stats.totalRxPackets, 3);
      expect(stats.totalTxPackets, 2);
      expect(stats.peakRxBps, 1024);
      expect(stats.peakTxBps, 512);

      final b0 = stats.bucketAt(t0.millisecondsSinceEpoch ~/ 1000);
      expect(b0.rxBytes, 350);
      expect(b0.txBytes, 80);
      expect(b0.rxPackets, 2);
      expect(b0.txPackets, 1);

      // 静默秒返回零桶
      final b1 = stats.bucketAt(t0.millisecondsSinceEpoch ~/ 1000 + 1);
      expect(b1.rxBytes, 0);
      expect(b1.txBytes, 0);

      // 周期总时长（t0..t4 共 5 秒）计算平均速率
      final summary = stats.summary(now: t0.add(const Duration(seconds: 4)));
      expect(summary.durationSec, 5);
      expect(summary.avgRxBps, closeTo(1374 / 5, 1e-6));
      expect(summary.avgTxBps, closeTo(592 / 5, 1e-6));
    });

    test('乱序时间戳插入仍保持稀疏数组严格有序且峰值准确', () {
      final stats = SessionTrafficStats();
      final base = DateTime.utc(2026, 12, 29, 10, 0, 10);
      stats.recordRx(100, base);
      stats.recordRx(200, base.add(const Duration(seconds: 5)));
      // 回插早于当前活跃秒的记录
      stats.recordRx(900, base.add(const Duration(seconds: 2)));
      stats.recordRx(50, base);

      expect(stats.bucketCount, 3);
      expect(stats.peakRxBps, 900);
      final snap = stats.takeSnapshot(now: base.add(const Duration(seconds: 5)));
      expect(snap.epochSecs[0] < snap.epochSecs[1], isTrue);
      expect(snap.epochSecs[1] < snap.epochSecs[2], isTrue);
      expect(snap.rxBytes[0], 150);
      expect(snap.rxBytes[1], 900);
      expect(snap.rxBytes[2], 200);
    });

    test('clear 彻底清空并重置所有汇总状态', () {
      final stats = SessionTrafficStats();
      final now = DateTime.utc(2026, 12, 29, 10, 0, 0);
      stats.recordRx(4096, now);
      stats.recordTx(2048, now.add(const Duration(seconds: 1)));
      stats.clear();

      expect(stats.hasData, isFalse);
      expect(stats.bucketCount, 0);
      expect(stats.totalRxBytes, 0);
      expect(stats.totalTxBytes, 0);
      expect(stats.peakRxBps, 0);
      expect(stats.peakTxBps, 0);
      expect(stats.summary().hasData, isFalse);
    });

    test('视口抽稀在 24 小时跨度下保持点数有界且保留尖峰峰值', () {
      final stats = SessionTrafficStats();
      final base = DateTime.utc(2026, 12, 29, 0, 0, 0);
      // 模拟跨度 86,400 秒，包含一个尖峰秒
      stats.recordRx(100, base);
      stats.recordRx(500000, base.add(const Duration(hours: 12)));
      stats.recordTx(300000, base.add(const Duration(hours: 18)));
      stats.recordRx(100, base.add(const Duration(hours: 23, minutes: 59, seconds: 59)));

      final startSec = base.millisecondsSinceEpoch ~/ 1000;
      final endSec = startSec + 86399;
      final samples = stats.sampleViewport(
        startSec: startSec,
        endSec: endSec,
        maxPoints: 240,
      );

      expect(samples.length, 240);
      final maxRx = samples.map((s) => s.rxBps).reduce((a, b) => a > b ? a : b);
      final maxTx = samples.map((s) => s.txBps).reduce((a, b) => a > b ? a : b);
      expect(maxRx, 500000);
      expect(maxTx, 300000);
    });
  });

  group('SessionTrafficExport', () {
    test('CSV 与单文件 HTML 报告格式正确且防 XSS', () async {
      final stats = SessionTrafficStats();
      final base = DateTime.utc(2026, 12, 29, 12, 0, 0);
      stats.recordRx(512, base);
      stats.recordTx(256, base.add(const Duration(seconds: 2)));

      final snap = stats.takeSnapshot(now: base.add(const Duration(seconds: 2)));
      final csv = buildTrafficCsv(snap);
      expect(csv.startsWith('\uFEFFtimestamp,epoch_sec,rx_bytes,tx_bytes'), isTrue);
      // t0, t1(补0), t2 共 3 行数据 + 1 行表头
      final lines = csv.trim().split('\n');
      expect(lines.length, 4);
      expect(lines[2], contains(',0,0,0,0,0,0'));

      final html = buildTrafficHtmlReport(
        snap,
        sessionLabel: 'COM3 <script>alert(1)</script>',
        darkTheme: true,
        exportedAt: base.add(const Duration(seconds: 3)),
      );
      expect(html, contains('data-theme="dark"'));
      expect(html, contains('&lt;script&gt;alert(1)&lt;/script&gt;'));
      expect(html, isNot(contains('<script>alert(1)</script>')));
      expect(html, isNot(contains('http://')));
      expect(html, isNot(contains('https://')));

      final tempDir = await Directory.systemTemp.createTemp('clovecom_traffic_test_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final csvFile = File('${tempDir.path}/out.csv');
      final htmlFile = File('${tempDir.path}/out.html');
      final csvBytes = await exportTrafficCsvFile(snap, csvFile);
      final htmlBytes = await exportTrafficHtmlFile(
        snap,
        htmlFile,
        sessionLabel: 'COM3',
        darkTheme: false,
      );
      expect(csvBytes, greaterThan(0));
      expect(htmlBytes, greaterThan(0));
      expect(await csvFile.exists(), isTrue);
      expect(await htmlFile.exists(), isTrue);
    });

    test('建议文件名清洗非法字符', () {
      final name = suggestedTrafficExportFileName(
        'COM3 / UART:115200',
        TrafficExportFormat.html,
        now: DateTime(2026, 12, 29, 9, 5, 8),
      );
      expect(name, 'clovecom-traffic-COM3_UART_115200-20261229-090508.html');
    });

    test('统计字节与速率达到下一量级时自动转换单位', () {
      expect(formatTrafficBytes(512), '512 B');
      expect(formatTrafficBytes(1024), '1.0 KB');
      expect(formatTrafficBytes(1024 * 1024), '1.00 MB');
      expect(formatTrafficBytes(1024 * 1024 * 1024), '1.00 GB');
      expect(formatTrafficBytes(1024 * 1024 * 1024 * 1024), '1.00 TB');

      expect(formatTrafficRate(0), '0 B/s');
      expect(formatTrafficRate(512), '512 B/s');
      expect(formatTrafficRate(1024), '1.0 KB/s');
      expect(formatTrafficRate(1024 * 1024), '1.00 MB/s');
      expect(formatTrafficRate(1024 * 1024 * 1024), '1.00 GB/s');
    });
  });
}
