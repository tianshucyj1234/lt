import 'dart:convert';

import '../db/zy_db.dart';
import '../event/zy_event.dart';
import '../diagnosis/diagnosis_service.dart';
import '../memory/memory_service.dart';
import '../provider/provider_service.dart';

class RuleResult {
  final bool produced;
  final String summary;
  final String runId;

  const RuleResult({
    required this.produced,
    required this.summary,
    required this.runId,
  });
}

/// 规则引擎（DAG）：确定性节点优先；AI / 确认 / 通知将在后续接入
class RuleEngine {
  RuleEngine._();

  static Future<RuleResult> processEvent(String eventId) async {
    final db = ZyDb.instance;
    final raw = db.raw;
    if (raw == null) {
      return const RuleResult(produced: false, summary: '', runId: '');
    }
    final map = db.eventById(eventId);
    if (map == null) {
      return const RuleResult(produced: false, summary: '', runId: '');
    }
    final ev = ZyEvent.fromMap(map);
    final defs = db.workflowDefsForRun();
    var produced = false;
    var runId = '';
    final summaries = <String>[];

    for (final def in defs) {
      if (!_triggerMatches(def, ev)) continue;
      final r = await _runRule(def, ev);
      if (r.runId.isNotEmpty) runId = r.runId;
      if (r.produced) produced = true;
      if (r.summary.isNotEmpty) summaries.add(r.summary);
    }

    final summary = summaries.join('；');
    if (produced) {
      db.updateInboxCardForEvent(eventId,
          state: 'processed', summary: summary);
    } else {
      db.updateInboxCardForEvent(eventId,
          state: 'needs_review',
          reasonCode: 'parse_failed',
          reasonDetail: '规则没命中，需要你看一眼');
    }
    return RuleResult(produced: produced, summary: summary, runId: runId);
  }

  static bool _triggerMatches(Map<String, Object?> def, ZyEvent ev) {
    try {
      final t = jsonDecode('${def['trigger_json'] ?? '{}'}');
      if (t is! Map) return true;
      final types = t['types'];
      if (types is List && !types.contains(ev.type)) return false;
      final sources = t['sources'];
      if (sources is List && !sources.contains(ev.source)) return false;
      return true;
    } catch (_) {
      return true;
    }
  }

  static Future<RuleResult> _runRule(
      Map<String, Object?> def, ZyEvent ev) async {
    final db = ZyDb.instance;
    final raw = db.raw;
    if (raw == null) {
      return const RuleResult(produced: false, summary: '', runId: '');
    }
    final runId = db.newId('run');
    final now = DateTime.now().millisecondsSinceEpoch;
    final workflowId = '${def['id']}';
    raw.execute(
      'INSERT INTO workflow_runs(id, repo_id, workflow_id, workflow_version, '
      'trigger_event_id, status, started) VALUES(?,?,?,?,?,?,?)',
      [runId, db.repoId, workflowId, (def['version'] as int?) ?? 1, ev.id,
       'running', now],
    );

    Map<String, dynamic> dag;
    try {
      dag = Map<String, dynamic>.from(
          jsonDecode('${def['dag_json']}') as Map);
    } catch (_) {
      _finishRun(raw, runId, 'failed', now, 'dag 解析失败');
      return RuleResult(produced: false, summary: '', runId: runId);
    }

    final nodes = <String, Map<String, dynamic>>{};
    for (final n in (dag['nodes'] as List? ?? <dynamic>[])) {
      if (n is Map) {
        nodes['${n['id']}'] = Map<String, dynamic>.from(n);
      }
    }
    final ctx = <String, dynamic>{
      'event': {
        'id': ev.id,
        'source': ev.source,
        'type': ev.type,
        'title': ev.title,
        'original_text': ev.originalText,
        'ts': ev.ts,
      },
      'text': ev.originalText,
    };

    var nodeId = '${dag['entry'] ?? ''}';
    var steps = 0;
    var produced = false;
    String? lastSummary;

    try {
      while (nodes.containsKey(nodeId) && steps < 50) {
        steps++;
        final node = nodes[nodeId]!;
        final nodeType = '${node['type']}';
        final started = DateTime.now().millisecondsSinceEpoch;
        String? next;

        switch (nodeType) {
          case 'extract':
            final pattern = '${node['pattern'] ?? ''}';
            final text = '${ctx['text'] ?? ''}';
            String? val;
            try {
              final m = RegExp(pattern).firstMatch(text);
              if (m != null) {
                final g = (node['group'] as num?)?.toInt() ?? 1;
                val = m.group(g) ?? m.group(0);
              }
            } catch (_) {}
            ctx['${node['as']}'] = val;
            next = node['next'] as String?;
            break;
          case 'condition':
            final bool ok;
            if (node['any'] is List) {
              ok = (node['any'] as List).any((f) {
                final v = _lookup(ctx, '$f');
                return v != null && '$v'.isNotEmpty;
              });
            } else {
              ok = _evalCondition(
                  node['op'], _lookup(ctx, '${node['field']}'), node['value']);
            }
            next = '${ok ? node['onTrue'] : node['onFalse']}';
            break;
          case 'memory':
            final title = _interp('${node['title'] ?? ''}', ctx);
            final body = _interp('${node['body'] ?? ''}', ctx);
            await MemoryService.save(
              layer: '${node['layer'] ?? 'episodic'}',
              title: title,
              body: body,
              sourceEventId: ev.id,
            );
            produced = true;
            next = node['next'] as String?;
            break;
          case 'summary':
            lastSummary = _interp('${node['text'] ?? ''}', ctx);
            next = node['next'] as String?;
            break;
          case 'todo':
            final title = _interp('${node['title'] ?? ''}', ctx);
            final hours = (node['dueHours'] as num?)?.toInt() ?? 24;
            db.insertTodo(
              title: title,
              due: DateTime.now()
                  .add(Duration(hours: hours))
                  .millisecondsSinceEpoch,
            );
            produced = true;
            next = node['next'] as String?;
            break;
          case 'diagnose':
            final hit = DiagnosisService.diagnose('${ctx['text'] ?? ''}');
            if (hit == null) {
              next = '${node['onError'] ?? ''}';
            } else {
              ctx['diagnosis_title'] = hit.title;
              ctx['diagnosis_steps'] = hit.steps;
              next = node['next'] as String?;
            }
            break;
          case 'todosFromText': {
            final src = '${ctx['${node['field']}'] ?? ''}';
            var count = 0;
            void addItem(String raw) {
              final item = raw
                  .replaceFirst(RegExp(r'^[-*•]\s*'), '')
                  .replaceFirst(RegExp(r'^\d+[.)、]\s*'), '')
                  .trim();
              if (item.isEmpty || item.length > 80) return;
              if (item == '无' || item == '没有' || item == '暂无') return;
              ZyDb.instance.insertTodo(
                title: item,
                due: DateTime.now()
                    .add(const Duration(hours: 24))
                    .millisecondsSinceEpoch,
              );
              count++;
            }

            var inSection = false;
            for (final line in src.split('\n')) {
              final t = line.trim();
              if (t.isEmpty) continue;
              final header = RegExp(r'(行动项|待办|下一步|TODO)', caseSensitive: false).hasMatch(t);
              final bullet = RegExp(r'^[-*•]|^\d+[.、)]').hasMatch(t);
              if (header && !bullet) {
                inSection = true;
                final rest = t.replaceFirst(RegExp(r'^[^:：]*[:：]'), '').trim();
                if (rest.isNotEmpty) addItem(rest);
                continue;
              }
              if (inSection) {
                if (RegExp(r'^#+\s').hasMatch(t)) {
                  inSection = false;
                  continue;
                }
                addItem(t);
                if (count >= 5) break;
              }
            }
            if (count == 0) {
              for (final line in src.split('\n')) {
                final t = line.trim();
                if (RegExp(r'^[-*•]|^\d+[.、)]').hasMatch(t)) {
                  addItem(t);
                  if (count >= 5) break;
                }
              }
            }
            if (count > 0) produced = true;
            ctx['todo_count'] = count;
            next = node['next'] as String?;
            break;
          }
          case 'ai':
            final prompt = _interp('${node['prompt'] ?? ''}', ctx);
            final pid = ProviderService.firstId();
            if (pid == null) {
              ctx['__ai_error'] = '未配置模型';
              next = '${node['onError'] ?? node['next'] ?? ''}';
            } else {
              try {
                final out = await ProviderService.chat(
                  providerId: pid,
                  prompt: prompt,
                  system: node['system'] as String?,
                );
                ctx['${node['as'] ?? 'ai'}'] = out;
                next = node['next'] as String?;
              } catch (e) {
                ctx['__ai_error'] = '$e';
                next = '${node['onError'] ?? node['next'] ?? ''}';
              }
            }
            break;
          case 'stop':
            next = null;
            break;
          default:
            next = node['next'] as String?;
        }

        final dur = DateTime.now().millisecondsSinceEpoch - started;
        raw.execute(
          'INSERT INTO step_logs(id, run_id, node_id, node_type, input_json, '
          'output_json, decision_json, status, started, duration_ms, error) '
          'VALUES(?,?,?,?,?,?,?,?,?,?,?)',
          [db.newId('step'), runId, nodeId, nodeType, jsonEncode(node),
           null, null, 'ok', started, dur, null],
        );
        nodeId = next ?? '';
      }
      _finishRun(raw, runId, 'ok', now, null);
    } catch (e) {
      _finishRun(raw, runId, 'failed', now, '$e');
    }
    return RuleResult(
      produced: produced,
      summary: lastSummary ?? '',
      runId: runId,
    );
  }

  static void _finishRun(
      dynamic raw, String runId, String status, int started, String? error) {
    try {
      final now = DateTime.now().millisecondsSinceEpoch;
      raw.execute(
        'UPDATE workflow_runs SET status=?, finished=?, duration_ms=?, error_msg=? '
        'WHERE id=?',
        [status, now, now - started, error, runId],
      );
    } catch (_) {}
  }

  static dynamic _lookup(Map<String, dynamic> ctx, String path) {
    dynamic v = ctx;
    for (final p in path.split('.')) {
      if (v is Map && v.containsKey(p)) {
        v = v[p];
      } else {
        return null;
      }
    }
    return v;
  }

  static bool _evalCondition(String? op, dynamic left, dynamic right) {
    switch (op) {
      case 'exists':
        return left != null && '$left'.isNotEmpty;
      case 'truthy':
        return left == true || (left != null && '$left'.isNotEmpty);
      case 'equals':
        return '$left' == '$right';
      case 'contains':
        return left != null && '$left'.contains('$right');
      default:
        return false;
    }
  }

  static String _interp(String s, Map<String, dynamic> ctx) {
    return s.replaceAllMapped(RegExp(r'\{\{\s*([\w.]+)\s*\}\}'), (m) {
      final v = _lookup(ctx, m.group(1)!);
      return v == null ? '' : '$v';
    });
  }
}
