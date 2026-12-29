import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../db/zy_db.dart';
import '../event/zy_event.dart';
import '../diagnosis/diagnosis_service.dart';
import '../memory/memory_service.dart';
import '../platform/shizuku_bridge.dart';
import '../platform/platform_bridge.dart';
import '../provider/provider_service.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class RuleResult {
  final bool produced;
  final String summary;
  final String runId;
  final bool needsConfirm;

  const RuleResult({
    required this.produced,
    required this.summary,
    required this.runId,
    this.needsConfirm = false,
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
    var anyConfirm = false;
    final summaries = <String>[];

    for (final def in defs) {
      if (!_triggerMatches(def, ev)) continue;
      final r = await _runRule(def, ev);
      if (r.runId.isNotEmpty) runId = r.runId;
      if (r.produced) produced = true;
      if (r.needsConfirm) anyConfirm = true;
      if (r.summary.isNotEmpty) summaries.add(r.summary);
    }

    final summary = summaries.join('；');
    if (anyConfirm) {
      db.updateInboxCardForEvent(eventId,
          state: 'needs_review',
          reasonCode: 'confirm',
          reasonDetail: summary.isEmpty ? '规则在等你确认' : summary);
    } else if (produced) {
      db.updateInboxCardForEvent(eventId,
          state: 'processed', summary: summary);
    } else {
      db.updateInboxCardForEvent(eventId,
          state: 'needs_review',
          reasonCode: 'parse_failed',
          reasonDetail: '规则没命中，需要你看一眼');
    }
    return RuleResult(
        produced: produced,
        summary: summary,
        runId: runId,
        needsConfirm: anyConfirm);
  }

  /// 试跑：不落库、不真正发通知/请求/写文件、不调用模型，只返回路径轨迹
  static Future<List<Map<String, dynamic>>> dryRun(
      String workflowId, String text) async {
    final db = ZyDb.instance;
    if (db.raw == null) return [];
    final def = db.workflowDefById(workflowId);
    if (def == null) return [];
    final ev = ZyEvent(
      id: 'dry',
      source: 'manual',
      type: 'text',
      title: '试跑',
      originalText: text,
      ts: DateTime.now().millisecondsSinceEpoch,
    );
    final trace = <Map<String, dynamic>>[];
    await _runRule(def, ev, dryRun: true, trace: trace);
    return trace;
  }

  /// 返回 DAG 中的环路（没有则返回空）
  static List<String> findCycle(Map<String, dynamic> dag) {
    final nodes = <String, Map<String, dynamic>>{};
    for (final n in (dag['nodes'] as List? ?? <dynamic>[])) {
      if (n is Map) nodes['${n['id']}'] = Map<String, dynamic>.from(n);
    }
    final color = <String, int>{};
    final stack = <String>[];
    final cycle = <String>[];
    bool dfs(String id) {
      if (color[id] == 1) {
        final idx = stack.indexOf(id);
        cycle.addAll(stack.sublist(idx < 0 ? 0 : idx));
        cycle.add(id);
        return true;
      }
      if (color[id] == 2) return false;
      color[id] = 1;
      stack.add(id);
      final n = nodes[id];
      if (n != null) {
        for (final k in ['next', 'onTrue', 'onFalse', 'onError']) {
          final t = n[k];
          if (t is String && nodes.containsKey(t)) {
            if (dfs(t)) return true;
          }
        }
      }
      stack.removeLast();
      color[id] = 2;
      return false;
    }

    for (final id in nodes.keys) {
      if (dfs(id)) break;
    }
    return cycle;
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
      Map<String, Object?> def, ZyEvent ev,
      {bool dryRun = false, List<Map<String, dynamic>>? trace}) async {
    final db = ZyDb.instance;
    final raw = db.raw;
    if (raw == null) {
      return const RuleResult(produced: false, summary: '', runId: '');
    }
    final runId =
        dryRun ? 'dry_${DateTime.now().millisecondsSinceEpoch}' : db.newId('run');
    final now = DateTime.now().millisecondsSinceEpoch;
    final workflowId = '${def['id']}';
    final timeoutMs = ((def['timeoutSec'] as num?)?.toInt() ?? 60) * 1000;
    if (!dryRun) {
      raw.execute(
        'INSERT INTO workflow_runs(id, repo_id, workflow_id, workflow_version, '
        'trigger_event_id, status, started) VALUES(?,?,?,?,?,?,?)',
        [runId, db.repoId, workflowId, (def['version'] as int?) ?? 1, ev.id,
         'running', now],
      );
    }

    Map<String, dynamic> dag;
    try {
      dag = Map<String, dynamic>.from(
          jsonDecode('${def['dag_json']}') as Map);
    } catch (_) {
      if (!dryRun) _finishRun(raw, runId, 'failed', now, 'dag 解析失败');
      return RuleResult(produced: false, summary: '', runId: runId);
    }

    final nodes = <String, Map<String, dynamic>>{};
    for (final n in (dag['nodes'] as List? ?? <dynamic>[])) {
      if (n is Map) {
        nodes['${n['id']}'] = Map<String, dynamic>.from(n);
      }
    }
    final cycle = findCycle(dag);
    if (cycle.isNotEmpty) {
      if (!dryRun) {
        _finishRun(raw, runId, 'failed', now, '规则存在环路：${cycle.join(' → ')}');
      }
      trace?.add(
          {'status': 'failed', 'message': '规则存在环路：${cycle.join(' → ')}'});
      return const RuleResult(produced: false, summary: '', runId: '');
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
    var needsConfirm = false;
    String? lastSummary;

    try {
      while (nodes.containsKey(nodeId) && steps < 50) {
        steps++;
        if (DateTime.now().millisecondsSinceEpoch - now > timeoutMs) {
          if (!dryRun) _finishRun(raw, runId, 'timeout', now, '超过规则超时时间');
          trace?.add({'status': 'timeout', 'message': '超过规则超时时间'});
          break;
        }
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
            if (!dryRun) {
              await MemoryService.save(
                layer: '${node['layer'] ?? 'episodic'}',
                title: title,
                body: body,
                sourceEventId: ev.id,
              );
            }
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
            if (!dryRun) {
              db.insertTodo(
                title: title,
                due: DateTime.now()
                    .add(Duration(hours: hours))
                    .millisecondsSinceEpoch,
              );
            }
            produced = true;
            next = node['next'] as String?;
            break;
          case 'notify':
            final title = _interp('${node['title'] ?? '知忆'}', ctx);
            final body = _interp('${node['body'] ?? ''}', ctx);
            if (!dryRun) {
              try {
                await PlatformBridge.notifyLocal(title, body);
              } catch (_) {}
            }
            produced = true;
            ctx['notify_body'] = body;
            next = node['next'] as String?;
            break;
          case 'http':
            final url = _interp('${node['url'] ?? ''}', ctx).trim();
            final method = '${node['method'] ?? 'GET'}'.toUpperCase();
            final headers = <String, String>{};
            if (node['headers'] is Map) {
              for (final e in (node['headers'] as Map).entries) {
                headers['${e.key}'] = _interp('${e.value}', ctx);
              }
            }
            final body = _interp('${node['body'] ?? ''}', ctx);
            final asKey = '${node['as'] ?? 'http'}';
            if (url.isEmpty) {
              ctx['__http_error'] = 'url 为空';
              next = '${node['onError'] ?? node['next'] ?? ''}';
            } else if (dryRun) {
              ctx[asKey] = '（试跑：未发起请求）';
              produced = true;
              next = node['next'] as String?;
            } else {
              try {
                final uri = Uri.parse(url);
                final resp = method == 'POST'
                    ? await http
                        .post(uri, headers: headers, body: body)
                        .timeout(const Duration(seconds: 20))
                    : await http
                        .get(uri, headers: headers)
                        .timeout(const Duration(seconds: 20));
                ctx[asKey] = resp.body;
                ctx['http_status'] = resp.statusCode;
                produced = true;
                if (resp.statusCode >= 400 && node['onError'] != null) {
                  next = '${node['onError']}';
                } else {
                  next = node['next'] as String?;
                }
              } catch (e) {
                ctx['__http_error'] = '$e';
                next = '${node['onError'] ?? node['next'] ?? ''}';
              }
            }
            break;
          case 'calendar': {
            final rawTitle = _interp('${node['title'] ?? ''}', ctx);
            final title = rawTitle.trim().isEmpty ? '日程' : rawTitle.trim();
            final hours = (node['dueHours'] as num?)?.toInt() ?? 24;
            final start = DateTime.now().add(Duration(hours: hours));
            final end = start.add(const Duration(hours: 1));
            if (!dryRun) {
              try {
                String stamp(DateTime d) => d
                    .toUtc()
                    .toIso8601String()
                    .split('.')
                    .first
                    .replaceAll('-', '')
                    .replaceAll(':', '') +
                    'Z';
                final dir = await getApplicationDocumentsDirectory();
                final f = File(p.join(
                    dir.path, 'exports', 'zhiyi_${db.newId('cal')}.ics'));
                await f.parent.create(recursive: true);
                final ics = 'BEGIN:VCALENDAR\nVERSION:2.0\n'
                    'PRODID:-//ZhiYi//Calendar//ZH\nBEGIN:VEVENT\n'
                    'UID:${db.newId('uid')}\nDTSTAMP:${stamp(DateTime.now())}\n'
                    'DTSTART:${stamp(start)}\nDTEND:${stamp(end)}\n'
                    'SUMMARY:${title.replaceAll('\n', ' ')}\n'
                    'END:VEVENT\nEND:VCALENDAR\n';
                await f.writeAsString(ics);
                ctx['calendar_path'] = f.path;
              } catch (_) {}
            }
            produced = true;
            next = node['next'] as String?;
            break;
          }
          case 'script': {
            // 受限脚本：只做 {{ctx}} 模板插值，不执行任意代码
            final out = _interp('${node['template'] ?? ''}', ctx);
            ctx['${node['as'] ?? 'script'}'] = out;
            if (out.trim().isNotEmpty) produced = true;
            next = node['next'] as String?;
            break;
          }
          case 'shizuku': {
            final command = _interp('${node['command'] ?? ''}', ctx);
            final asKey = '${node['as'] ?? 'shizuku_out'}';
            if (command.trim().isEmpty) {
              next = '${node['onError'] ?? node['next'] ?? ''}';
              break;
            }
            if (dryRun) {
              ctx[asKey] = '（试跑：未执行 Shizuku 命令）';
              produced = true;
              next = node['next'] as String?;
              break;
            }
            final out = await ShizukuBridge.run(command);
            if (out == null) {
              ctx['__shizuku_error'] = 'Shizuku 未安装/未运行/未授权';
              next = '${node['onError'] ?? node['next'] ?? ''}';
            } else {
              ctx[asKey] = out;
              ctx['shizuku_out'] = out;
              produced = true;
              next = node['next'] as String?;
            }
            break;
          }
          case 'autoFill': {
            final text = _interp('${node['text'] ?? ''}', ctx);
            if (dryRun) {
              produced = true;
              next = node['next'] as String?;
              break;
            }
            if (text.trim().isEmpty) {
              next = '${node['onError'] ?? node['next'] ?? ''}';
              break;
            }
            final quoted =
                "'" + text.replaceAll("'", "'\\''").replaceAll(' ', '%s') + "'";
            final out = await ShizukuBridge.run('input text $quoted');
            if (out == null) {
              ctx['__autofill_error'] = 'Shizuku 未安装/未运行/未授权';
              next = '${node['onError'] ?? node['next'] ?? ''}';
            } else {
              ctx['autofill_out'] = out;
              produced = true;
              next = node['next'] as String?;
            }
            break;
          }
          case 'confirm':
            needsConfirm = true;
            ctx['__confirm'] = true;
            lastSummary = _interp('${node['text'] ?? '规则在等你确认'}', ctx);
            next = null;
            break;
          case 'file':
            final name = _interp('${node['name'] ?? 'zhiyi.txt'}', ctx)
                .replaceAll('/', '_')
                .replaceAll('..', '_');
            final content = _interp('${node['content'] ?? ''}', ctx);
            if (!dryRun) {
              try {
                final dir = await getApplicationDocumentsDirectory();
                final f = File(p.join(dir.path, 'exports', name));
                await f.parent.create(recursive: true);
                await f.writeAsString(content);
                ctx['file_path'] = f.path;
              } catch (_) {}
            }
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
              if (!dryRun) {
                ZyDb.instance.insertTodo(
                  title: item,
                  due: DateTime.now()
                      .add(const Duration(hours: 24))
                      .millisecondsSinceEpoch,
                );
              }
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
            if (dryRun) {
              ctx['${node['as'] ?? 'ai'}'] = '（试跑：未调用模型）';
              next = node['next'] as String?;
              break;
            }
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
                ).timeout(const Duration(seconds: 40));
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
        if (!dryRun) {
          raw.execute(
            'INSERT INTO step_logs(id, run_id, node_id, node_type, input_json, '
            'output_json, decision_json, status, started, duration_ms, error) '
            'VALUES(?,?,?,?,?,?,?,?,?,?,?)',
            [db.newId('step'), runId, nodeId, nodeType, jsonEncode(node),
             null, null, 'ok', started, dur, null],
          );
        }
        trace?.add({
          'node': nodeId,
          'type': nodeType,
          'next': next ?? '',
          'duration_ms': dur,
          'status': 'ok',
        });
        nodeId = next ?? '';
      }
      if (!dryRun) _finishRun(raw, runId, 'ok', now, null);
    } catch (e) {
      if (!dryRun) _finishRun(raw, runId, 'failed', now, '$e');
    }
    return RuleResult(
      produced: produced,
      summary: lastSummary ?? '',
      runId: runId,
      needsConfirm: needsConfirm,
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
