import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:zhiyi/core/backup/backup_service.dart';
import 'package:zhiyi/core/event/zy_event.dart';
import 'package:zhiyi/core/memory/memory_vector_service.dart';
import 'package:zhiyi/core/rule/rule_engine.dart';

void main() {
  test('DAG 环检测：有环返回路径，无环返回空', () {
    final cyclic = {
      'entry': 'a',
      'nodes': [
        {'id': 'a', 'type': 'extract', 'next': 'b'},
        {'id': 'b', 'type': 'extract', 'next': 'a'},
      ],
    };
    expect(RuleEngine.findCycle(cyclic), isNotEmpty);

    final acyclic = {
      'entry': 'a',
      'nodes': [
        {'id': 'a', 'type': 'extract', 'next': 'b'},
        {'id': 'b', 'type': 'stop'},
      ],
    };
    expect(RuleEngine.findCycle(acyclic), isEmpty);
  });

  test('本地向量确定且归一化', () {
    final a = MemoryVectorService.embed('知忆 本地 向量');
    final b = MemoryVectorService.embed('知忆 本地 向量');
    expect(a.length, 64);
    expect(a, b);
    var norm = 0.0;
    for (final x in a) {
      norm += x * x;
    }
    expect(norm, closeTo(1.0, 0.001));
  });

  test('恢复演练预览只解析不写库', () {
    final raw = jsonEncode({
      'app': 'zhiyi',
      'tables': {
        'events': [
          {'id': '1'}
        ],
        'todos': []
      }
    });
    final p = BackupService.preview(raw);
    expect((p['tables'] as Map)['events'], 1);
    expect((p['tables'] as Map)['todos'], 0);
  });

  test('事件来源标签', () {
    expect(ZyEvent.sourceLabel('rss'), 'RSS');
    expect(ZyEvent.sourceLabel('webhook'), 'Webhook');
    expect(ZyEvent.sourceLabel(''), '未知');
  });
}
