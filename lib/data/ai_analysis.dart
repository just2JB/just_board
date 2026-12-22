import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../common/format.dart';
import 'models.dart';

/// 내 일정 AI 분석. 노트북에 깔린 Codex CLI(ChatGPT 로그인)를 불러서 돌린다.
/// API 키 없이 구독으로 돌고, 읽기 전용 샌드박스라 파일은 건드리지 못한다.
/// 답은 [analysisSchema] 모양의 JSON으로만 받는다.
class AiAnalyzer {
  /// codex.exe 위치. PATH에 없으면 Codex 앱이 깔아 둔 최신 것을 찾는다.
  static Future<String?> findCodex() async {
    final local = Platform.environment['LOCALAPPDATA'];
    if (local != null) {
      final bin = Directory('$local\\OpenAI\\Codex\\bin');
      if (await bin.exists()) {
        final found = <File>[];
        await for (final d in bin.list()) {
          final exe = File('${d.path}\\codex.exe');
          if (d is Directory && await exe.exists()) found.add(exe);
        }
        if (found.isNotEmpty) {
          found.sort(
            (a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()),
          );
          return found.first.path;
        }
      }
    }
    try {
      final r = await Process.run('where', ['codex']);
      final line = '${r.stdout}'.split('\n').first.trim();
      if (r.exitCode == 0 && line.isNotEmpty) return line;
    } catch (_) {}
    return null;
  }

  static Future<Analysis> run({
    required List<CalendarEvent> events,
    required List<Note> notes,
    required List<DDay> ddays,
    DateTime? now,
  }) async {
    final codex = await findCodex();
    if (codex == null) {
      throw const AnalysisError('Codex CLI를 못 찾았어. Codex 앱이 깔려 있는지 봐줘.');
    }
    final at = now ?? DateTime.now();
    final tmp = await Directory.systemTemp.createTemp('just_board_ai_');
    try {
      final schema = File('${tmp.path}\\schema.json');
      final out = File('${tmp.path}\\out.json');
      await schema.writeAsString(jsonEncode(analysisSchema));

      final p = await Process.start(codex, [
        'exec',
        '--sandbox', 'read-only',
        '--skip-git-repo-check',
        '--ephemeral',
        '--color', 'never',
        '--output-schema', schema.path,
        '-o', out.path,
        '-', // 프롬프트는 stdin으로
      ], workingDirectory: tmp.path);
      p.stdin.add(utf8.encode(buildPrompt(events, notes, ddays, at)));
      await p.stdin.close();
      final err = StringBuffer();
      p.stdout.drain<void>();
      p.stderr.transform(utf8.decoder).listen(err.write);

      final code = await p.exitCode.timeout(
        const Duration(minutes: 3),
        onTimeout: () {
          p.kill();
          throw const AnalysisError('3분이 넘어서 멈췄어. 다시 해줘.');
        },
      );
      if (code != 0 || !await out.exists()) {
        final why = err.toString().trim().split('\n').lastOrNull ?? '';
        throw AnalysisError('Codex가 실패했어 ($code). $why'.trim());
      }
      return parseAnalysis(await out.readAsString(), {
        for (final n in notes) n.id,
      }, at);
    } finally {
      tmp.delete(recursive: true).ignore();
    }
  }

  // ── 마지막 결과 저장 (%APPDATA%\just_board\analysis.json) ──

  static File? get _file {
    final dir = Platform.environment['APPDATA'];
    return dir == null ? null : File('$dir\\just_board\\analysis.json');
  }

  static Future<Analysis?> load() async {
    final f = _file;
    if (f == null || !await f.exists()) return null;
    try {
      final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      return analysisFromJson(j);
    } catch (_) {
      return null;
    }
  }

  static Future<void> save(Analysis a) async {
    final f = _file;
    if (f == null) return;
    await f.parent.create(recursive: true);
    await f.writeAsString(jsonEncode(analysisToJson(a)));
  }
}

class AnalysisError implements Exception {
  const AnalysisError(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Codex에 주는 답 모양. 구조화 출력이라 모든 칸이 required.
const analysisSchema = {
  'type': 'object',
  'properties': {
    'summary': {'type': 'string'},
    'busy': {
      'type': 'array',
      'items': {'type': 'string'},
    },
    'free': {
      'type': 'array',
      'items': {'type': 'string'},
    },
    'order': {
      'type': 'array',
      'items': {
        'type': 'object',
        'properties': {
          'noteId': {'type': 'string'},
          'reason': {'type': 'string'},
        },
        'required': ['noteId', 'reason'],
        'additionalProperties': false,
      },
    },
  },
  'required': ['summary', 'busy', 'free', 'order'],
  'additionalProperties': false,
};

String _day(DateTime d) => '${d.month}/${d.day}(${weekdayName(d)})';

/// 앞으로 7일 일정, 남은 메모(제목과 태그만), D-day를 한국어 프롬프트로
String buildPrompt(
  List<CalendarEvent> events,
  List<Note> notes,
  List<DDay> ddays,
  DateTime now,
) {
  final b = StringBuffer()
    ..writeln('너는 대학생의 일정 비서야. 아래 일정과 할 일을 보고 이번 주를 정리해 줘.')
    ..writeln('지금은 ${_day(now)} ${hhmm(now)}, 서울 시간.')
    ..writeln()
    ..writeln('## 앞으로 7일 일정');
  if (events.isEmpty) b.writeln('(없음)');
  for (final e in events) {
    final when = e.allDay
        ? '${_day(e.start)} 종일'
        : '${_day(e.start)} ${hhmm(e.start)}-${hhmm(e.end)}';
    b.writeln(
      '- $when ${e.title}'
      '${e.isClass ? ' [수업]' : ''}'
      '${e.location == null ? '' : ' @${e.location}'}',
    );
  }
  b
    ..writeln()
    ..writeln('## 남은 할 일 (id, 태그, 제목)');
  if (notes.isEmpty) b.writeln('(없음)');
  for (final n in notes) {
    b.writeln('- ${n.id} [${n.tag}] ${n.title}${n.pinned ? ' (고정)' : ''}');
  }
  b
    ..writeln()
    ..writeln('## 다가오는 날');
  for (final d in ddays) {
    final left = d.daysLeft(now);
    if (left >= 0) {
      b.writeln('- ${d.name}: ${_day(d.nextDate(now))} (${dLabel(left)})');
    }
  }
  b
    ..writeln()
    ..writeln('## 답하는 법 (반말, 짧게)')
    ..writeln('- summary: 이번 주가 어떤지와 지금 뭘 하면 좋은지 2문장 이내')
    ..writeln('- busy: 바쁜 날 최대 3개. 예: "10/28(수) 수업 3개 + 21시 회의"')
    ..writeln('- free: 할 일 하기 좋은 빈 시간 최대 3개. 예: "10/27(화) 15:00-18:00"')
    ..writeln('- order: 먼저 할 할 일 최대 3개. noteId는 위 목록의 id 그대로, reason은 10자 안팎')
    ..writeln('- 파일을 읽거나 명령을 실행하지 말고 위 내용만 보고 답해.');
  return b.toString();
}

/// Codex 답 → 분석 결과. 목록에 없는 메모 id는 버린다.
Analysis parseAnalysis(String text, Set<String> noteIds, DateTime at) {
  final Map<String, dynamic> j;
  try {
    j = jsonDecode(text) as Map<String, dynamic>;
  } catch (_) {
    throw const AnalysisError('Codex 답을 읽지 못했어.');
  }
  final summary = (j['summary'] as String? ?? '').trim();
  if (summary.isEmpty) throw const AnalysisError('Codex 답이 비었어.');
  List<String> lines(Object? v) => [
    for (final s in (v as List? ?? const []))
      if (s is String && s.trim().isNotEmpty) s.trim(),
  ].take(3).toList();
  return Analysis(
    summary: summary,
    busy: lines(j['busy']),
    free: lines(j['free']),
    priorities: [
      for (final o in (j['order'] as List? ?? const []))
        if (o is Map && noteIds.contains(o['noteId']))
          Priority(
            noteId: o['noteId'] as String,
            reason: (o['reason'] as String? ?? '').trim(),
          ),
    ].take(3).toList(),
    at: at,
  );
}

Map<String, dynamic> analysisToJson(Analysis a) => {
  'summary': a.summary,
  'busy': a.busy,
  'free': a.free,
  'order': [
    for (final p in a.priorities) {'noteId': p.noteId, 'reason': p.reason},
  ],
  'at': a.at?.toIso8601String(),
};

Analysis analysisFromJson(Map<String, dynamic> j) {
  final at = j['at'] is String ? DateTime.tryParse(j['at'] as String) : null;
  final a = parseAnalysis(jsonEncode(j), {
    for (final o in (j['order'] as List? ?? const []))
      if (o is Map && o['noteId'] is String) o['noteId'] as String,
  }, at ?? DateTime.now());
  return Analysis(
    summary: a.summary,
    busy: a.busy,
    free: a.free,
    priorities: a.priorities,
    at: at,
  );
}
