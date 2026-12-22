import 'dart:io';

import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../engines/rule_engine.dart';
import '../models/ball.dart';
import '../models/match.dart';
import '../models/player.dart';
import '../models/team.dart';

/// Builds a full match scorecard as a PDF.
///
/// Everything is derived from the ball log rather than the live Player
/// objects, because those are reset at the innings break and would only ever
/// describe the second innings.
class ScorecardPdf {
  ScorecardPdf._();

  static final _green = PdfColor.fromInt(0xFF1B5E20);
  static final _grey = PdfColor.fromInt(0xFF616161);
  static final _lightGrey = PdfColor.fromInt(0xFFF0F0F0);

  /// Writes the scorecard to a temporary file and returns it, ready to share.
  static Future<File> build(CricketMatch match) async {
    final doc = pw.Document(
      title: '${match.team1.name} vs ${match.team2.name}',
      author: 'CricScores',
    );

    final battedFirst = RuleEngine.teamThatBattedFirst(match) ?? match.team1;
    final battedSecond =
        battedFirst.id == match.team1.id ? match.team2 : match.team1;

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        header: (ctx) => _header(match),
        footer: (ctx) => _footer(ctx),
        build: (ctx) => [
          _resultBanner(match),
          pw.SizedBox(height: 14),
          ..._inningsSection(
            match,
            innings: 1,
            battingTeam: battedFirst,
            bowlingTeam: battedSecond,
          ),
          pw.SizedBox(height: 18),
          ..._inningsSection(
            match,
            innings: 2,
            battingTeam: battedSecond,
            bowlingTeam: battedFirst,
          ),
        ],
      ),
    );

    final dir = await getTemporaryDirectory();
    final safeName =
        '${match.team1.name}_vs_${match.team2.name}'.replaceAll(
      RegExp(r'[^A-Za-z0-9_]'),
      '_',
    );
    final file = File('${dir.path}/CricScores_$safeName.pdf');
    await file.writeAsBytes(await doc.save());
    return file;
  }

  // ---------------------------------------------------------------------------
  // Page furniture
  // ---------------------------------------------------------------------------

  static pw.Widget _header(CricketMatch match) {
    return pw.Container(
      padding: const pw.EdgeInsets.only(bottom: 8),
      margin: const pw.EdgeInsets.only(bottom: 10),
      decoration: pw.BoxDecoration(
        border: pw.Border(bottom: pw.BorderSide(color: _green, width: 2)),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        crossAxisAlignment: pw.CrossAxisAlignment.end,
        children: [
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                '${match.team1.name} vs ${match.team2.name}',
                style: pw.TextStyle(
                  fontSize: 17,
                  fontWeight: pw.FontWeight.bold,
                  color: _green,
                ),
              ),
              pw.SizedBox(height: 2),
              pw.Text(
                '${match.config.totalOvers} overs  •  '
                '${DateFormat('d MMM yyyy').format(match.createdAt)}',
                style: pw.TextStyle(fontSize: 9, color: _grey),
              ),
            ],
          ),
          pw.Text(
            'CricScores',
            style: pw.TextStyle(
              fontSize: 10,
              fontWeight: pw.FontWeight.bold,
              color: _grey,
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _footer(pw.Context ctx) {
    return pw.Container(
      alignment: pw.Alignment.centerRight,
      margin: const pw.EdgeInsets.only(top: 8),
      child: pw.Text(
        'Page ${ctx.pageNumber} of ${ctx.pagesCount}',
        style: pw.TextStyle(fontSize: 8, color: _grey),
      ),
    );
  }

  static pw.Widget _resultBanner(CricketMatch match) {
    final result = match.result ??
        (match.isMatchComplete ? 'Match complete' : 'Match in progress');
    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: pw.BoxDecoration(
        color: _green,
        borderRadius: pw.BorderRadius.circular(4),
      ),
      child: pw.Text(
        result,
        style: pw.TextStyle(
          color: PdfColors.white,
          fontSize: 12,
          fontWeight: pw.FontWeight.bold,
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Innings
  // ---------------------------------------------------------------------------

  static List<pw.Widget> _inningsSection(
    CricketMatch match, {
    required int innings,
    required Team battingTeam,
    required Team bowlingTeam,
  }) {
    // During a super over the regular innings live in the backup fields.
    final balls = match.isSuperOver
        ? (innings == 1
            ? match.regularInnings1Balls
            : match.regularInnings2Balls)
        : (innings == 1 ? match.innings1Balls : match.innings2Balls);

    final runs = match.isSuperOver
        ? (innings == 1 ? match.regularInnings1Runs : match.regularInnings2Runs)
        : (innings == 1 ? match.innings1Runs : match.innings2Runs);
    final wickets = match.isSuperOver
        ? (innings == 1
            ? match.regularInnings1Wickets
            : match.regularInnings2Wickets)
        : (innings == 1 ? match.innings1Wickets : match.innings2Wickets);
    final legalBalls = match.isSuperOver
        ? (innings == 1
            ? match.regularInnings1Overs
            : match.regularInnings2Overs)
        : (innings == 1 ? match.innings1Overs : match.innings2Overs);

    if (balls.isEmpty) {
      return [
        pw.Text(
          '${battingTeam.name} — did not bat',
          style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
        ),
      ];
    }

    final batting = _battingRows(balls, battingTeam);
    final bowling = _bowlingRows(balls, bowlingTeam);
    final extras = _extras(balls);

    return [
      pw.Container(
        width: double.infinity,
        color: _lightGrey,
        padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              battingTeam.name,
              style:
                  pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
            ),
            pw.Text(
              '${runs < 0 ? 0 : runs}/$wickets  '
              '(${legalBalls ~/ 6}.${legalBalls % 6} ov)',
              style:
                  pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
            ),
          ],
        ),
      ),
      pw.SizedBox(height: 6),
      _table(
        headers: ['Batter', 'R', 'B', '4s', '6s', 'SR'],
        rows: batting,
        alignLeftFirst: true,
      ),
      pw.SizedBox(height: 4),
      pw.Text(
        'Extras  $extras',
        style: pw.TextStyle(fontSize: 9, color: _grey),
      ),
      pw.SizedBox(height: 10),
      _table(
        headers: ['Bowler', 'O', 'R', 'W', 'Econ'],
        rows: bowling,
        alignLeftFirst: true,
      ),
    ];
  }

  static pw.Widget _table({
    required List<String> headers,
    required List<List<String>> rows,
    bool alignLeftFirst = false,
  }) {
    pw.Widget cell(String text, {required bool header, required bool first}) {
      return pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 3),
        child: pw.Text(
          text,
          textAlign:
              (first && alignLeftFirst) ? pw.TextAlign.left : pw.TextAlign.right,
          style: pw.TextStyle(
            fontSize: 9,
            fontWeight: header ? pw.FontWeight.bold : pw.FontWeight.normal,
            color: header ? _green : null,
          ),
        ),
      );
    }

    return pw.Table(
      border: pw.TableBorder(
        horizontalInside: pw.BorderSide(color: _lightGrey, width: 0.8),
        bottom: pw.BorderSide(color: _lightGrey, width: 0.8),
      ),
      columnWidths: {
        0: const pw.FlexColumnWidth(4),
        for (var i = 1; i < headers.length; i++)
          i: const pw.FlexColumnWidth(1),
      },
      children: [
        pw.TableRow(
          children: [
            for (var i = 0; i < headers.length; i++)
              cell(headers[i], header: true, first: i == 0),
          ],
        ),
        for (final row in rows)
          pw.TableRow(
            children: [
              for (var i = 0; i < row.length; i++)
                cell(row[i], header: false, first: i == 0),
            ],
          ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Aggregation from the ball log
  // ---------------------------------------------------------------------------

  static List<List<String>> _battingRows(List<Ball> balls, Team team) {
    final runs = <String, int>{};
    final faced = <String, int>{};
    final fours = <String, int>{};
    final sixes = <String, int>{};
    final order = <String>[];
    final dismissal = <String, String>{};

    for (final b in balls) {
      if (!order.contains(b.batsmanId)) order.add(b.batsmanId);
      if (b.isWide) continue;

      faced[b.batsmanId] = (faced[b.batsmanId] ?? 0) + 1;
      if (!b.isBye && !b.isLegBye) {
        // On a no-ball only the runs off the bat belong to the batter; the
        // penalty run is an extra.
        runs[b.batsmanId] =
            (runs[b.batsmanId] ?? 0) + (b.isNoBall ? b.baseRuns : b.runsScored);
        if (b.baseRuns == 4) fours[b.batsmanId] = (fours[b.batsmanId] ?? 0) + 1;
        if (b.baseRuns == 6) sixes[b.batsmanId] = (sixes[b.batsmanId] ?? 0) + 1;
      }
      if (b.isWicket) {
        final out = b.outBatsmanId ?? b.batsmanId;
        dismissal[out] = _dismissalText(b, team);
      }
    }

    String nameOf(String id) =>
        team.playingXI
            .cast<Player?>()
            .firstWhere((p) => p?.id == id, orElse: () => null)
            ?.name ??
        team.squad
            .cast<Player?>()
            .firstWhere((p) => p?.id == id, orElse: () => null)
            ?.name ??
        'Unknown';

    return [
      for (final id in order)
        [
          '${nameOf(id)}${dismissal.containsKey(id) ? '\n  ${dismissal[id]}' : '\n  not out'}',
          '${runs[id] ?? 0}',
          '${faced[id] ?? 0}',
          '${fours[id] ?? 0}',
          '${sixes[id] ?? 0}',
          (faced[id] ?? 0) == 0
              ? '-'
              : (((runs[id] ?? 0) / faced[id]!) * 100).toStringAsFixed(1),
        ],
    ];
  }

  static String _dismissalText(Ball b, Team battingTeam) {
    switch (b.wicketType) {
      case WicketType.bowled:
        return 'b bowler';
      case WicketType.lbw:
        return 'lbw';
      case WicketType.caught:
        return 'caught';
      case WicketType.runOut:
        return 'run out';
      case WicketType.stumped:
        return 'stumped';
      case WicketType.hitWicket:
        return 'hit wicket';
      case WicketType.retiredHurt:
        return 'retired hurt';
      case WicketType.retiredOut:
        return 'retired out';
      case null:
        return 'out';
    }
  }

  static List<List<String>> _bowlingRows(List<Ball> balls, Team team) {
    final legal = <String, int>{};
    final conceded = <String, int>{};
    final wickets = <String, int>{};
    final order = <String>[];

    for (final b in balls) {
      if (!order.contains(b.bowlerId)) order.add(b.bowlerId);
      if (!b.isWide && !b.isNoBall) {
        legal[b.bowlerId] = (legal[b.bowlerId] ?? 0) + 1;
      }
      // Byes and leg-byes are not charged to the bowler.
      if (!b.isBye && !b.isLegBye) {
        conceded[b.bowlerId] = (conceded[b.bowlerId] ?? 0) + b.runsScored;
      }
      if (b.isWicket &&
          b.wicketType != WicketType.runOut &&
          b.wicketType != WicketType.retiredHurt &&
          b.wicketType != WicketType.retiredOut) {
        wickets[b.bowlerId] = (wickets[b.bowlerId] ?? 0) + 1;
      }
    }

    String nameOf(String id) =>
        team.playingXI
            .cast<Player?>()
            .firstWhere((p) => p?.id == id, orElse: () => null)
            ?.name ??
        'Unknown';

    return [
      for (final id in order)
        [
          nameOf(id),
          '${(legal[id] ?? 0) ~/ 6}.${(legal[id] ?? 0) % 6}',
          '${conceded[id] ?? 0}',
          '${wickets[id] ?? 0}',
          (legal[id] ?? 0) == 0
              ? '-'
              : ((conceded[id] ?? 0) / ((legal[id]!) / 6))
                  .toStringAsFixed(2),
        ],
    ];
  }

  static String _extras(List<Ball> balls) {
    var wides = 0, noBalls = 0, byes = 0, legByes = 0;
    for (final b in balls) {
      if (b.isWide) wides += b.runsScored;
      if (b.isNoBall) noBalls += 1;
      if (b.isBye) byes += b.runsScored;
      if (b.isLegBye) legByes += b.runsScored;
    }
    final total = wides + noBalls + byes + legByes;
    return '$total  (wd $wides, nb $noBalls, b $byes, lb $legByes)';
  }
}
