// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:markdown/markdown.dart' as md;

/// Renders a note's Markdown with real inline flow:
/// - display math `$$...$$` (block, via flutter_math_fork)
/// - inline math `$...$` / `\(...\)` (embedded as a WidgetSpan, so text keeps
///   flowing on the same line instead of being pushed to a new line)
/// - `**bold**`, `*italic*`, `++underline++`, `<c:#RRGGBB>color</c>`
/// - headings, lists, tables, code, `>` blockquotes/callouts
class MarkdownMath extends StatelessWidget {
  final String data;
  const MarkdownMath({super.key, required this.data});

  @override
  Widget build(BuildContext context) {
    final renderer = _NoteRenderer(context);
    final children = <Widget>[];

    for (final segment in splitDisplayMath(_normalize(data))) {
      if (segment.isMath) {
        children.add(_mathBlock(context, segment.text));
      } else if (segment.text.trim().isNotEmpty) {
        children.addAll(renderer.buildBlocks(segment.text));
      }
    }

    if (children.isEmpty) {
      return const SizedBox.shrink();
    }
    return SelectionArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );
  }

  Widget _mathBlock(BuildContext context, String tex) {
    final clean = sanitizeTex(tex);
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Center(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Math.tex(
            clean,
            mathStyle: MathStyle.display,
            textStyle: theme.textTheme.bodyLarge?.copyWith(fontSize: 18),
            onErrorFallback: (error) =>
                Text(clean, style: const TextStyle(fontFamily: 'monospace')),
          ),
        ),
      ),
    );
  }

  /// Normalise `\[...\]` and `\(...\)` delimiters to `$$...$$` / `$...$`.
  static String _normalize(String input) {
    return input
        .replaceAll(r'\[', r'$$')
        .replaceAll(r'\]', r'$$')
        .replaceAll(r'\(', r'$')
        .replaceAll(r'\)', r'$');
  }
}

class _NoteRenderer {
  final BuildContext context;
  late final ThemeData _theme = Theme.of(context);
  late final TextStyle _base = _theme.textTheme.bodyLarge!.copyWith(
    height: 1.6,
  );

  late final md.Document _doc = md.Document(
    blockSyntaxes: md.ExtensionSet.gitHubWeb.blockSyntaxes,
    inlineSyntaxes: [
      InlineMathSyntax(),
      UnderlineSyntax(),
      ColorSyntax(),
      ...md.ExtensionSet.gitHubWeb.inlineSyntaxes,
    ],
  );

  _NoteRenderer(this.context);

  List<Widget> buildBlocks(String text) {
    final out = <Widget>[];
    for (final node in _doc.parse(plainifyBareLatex(text))) {
      final widget = _block(node);
      if (widget != null) out.add(widget);
    }
    return out;
  }

  Widget? _block(md.Node node) {
    if (node is md.Text) {
      return _paragraph([TextSpan(text: node.text, style: _base)]);
    }
    if (node is! md.Element) return null;

    switch (node.tag) {
      case 'p':
        return _paragraph(_inline(node.children ?? [], _base));
      case 'h1':
      case 'h2':
      case 'h3':
      case 'h4':
      case 'h5':
      case 'h6':
        return _heading(node);
      case 'ul':
      case 'ol':
        return _list(node);
      case 'blockquote':
        return _blockquote(node);
      case 'pre':
      case 'code':
        return _codeBlock(node);
      case 'hr':
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: 10),
          child: Divider(height: 1),
        );
      case 'table':
        return _table(node);
      default:
        final spans = _inline(node.children ?? [], _base);
        return spans.isEmpty ? null : _paragraph(spans);
    }
  }

  Widget _paragraph(List<InlineSpan> spans) {
    if (spans.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Text.rich(TextSpan(style: _base, children: spans)),
    );
  }

  Widget _heading(md.Element node) {
    final level = int.tryParse(node.tag.substring(1)) ?? 3;
    final tt = _theme.textTheme;
    final base = switch (level) {
      1 => tt.headlineMedium,
      2 => tt.headlineSmall,
      3 => tt.titleLarge,
      4 => tt.titleMedium,
      5 => tt.titleSmall,
      _ => tt.bodyLarge,
    };
    final style = (base ?? _base).copyWith(
      fontWeight: FontWeight.bold,
      height: 1.4,
    );
    final spans = _inline(node.children ?? [], style);
    if (spans.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.only(top: level <= 2 ? 10 : 8, bottom: 4),
      child: Text.rich(TextSpan(style: style, children: spans)),
    );
  }

  Widget _list(md.Element list) {
    final ordered = list.tag == 'ol';
    var index = int.tryParse(list.attributes['start'] ?? '') ?? 1;
    final rows = <Widget>[];

    for (final child in list.children ?? []) {
      if (child is md.Element && child.tag == 'li') {
        rows.add(_listItem(child, ordered ? '${index++}.' : '•'));
      }
    }

    return Padding(
      padding: const EdgeInsets.only(left: 4, top: 4, bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: rows,
      ),
    );
  }

  Widget _listItem(md.Element item, String bullet) {
    final spans = <InlineSpan>[];
    final blocks = <Widget>[];

    for (final child in item.children ?? []) {
      if (child is md.Element &&
          (child.tag == 'ul' ||
              child.tag == 'ol' ||
              child.tag == 'blockquote' ||
              child.tag == 'pre' ||
              child.tag == 'table')) {
        final nested = _block(child);
        if (nested != null) blocks.add(nested);
      } else if (child is md.Element && child.tag == 'p') {
        spans.addAll(_inline(child.children ?? [], _base));
      } else {
        spans.addAll(_inline([child], _base));
      }
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 22, child: Text(bullet, style: _base)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (spans.isNotEmpty)
                  Text.rich(TextSpan(style: _base, children: spans)),
                ...blocks,
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _blockquote(md.Element quote) {
    final children = <Widget>[];
    for (final child in quote.children ?? []) {
      final widget = _block(child);
      if (widget != null) children.add(widget);
    }
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      decoration: BoxDecoration(
        color: _theme.colorScheme.primaryContainer.withValues(alpha: 0.35),
        border: Border(
          left: BorderSide(color: _theme.colorScheme.primary, width: 4),
        ),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );
  }

  Widget _codeBlock(md.Element element) {
    final code = element.textContent.replaceFirst(RegExp(r'\n$'), '');
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: _theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(6),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Text(code, style: _base.copyWith(fontFamily: 'monospace')),
      ),
    );
  }

  Widget _table(md.Element table) {
    final rows = <TableRow>[];
    for (final section in table.children ?? []) {
      if (section is! md.Element) continue;
      for (final row in section.children ?? []) {
        if (row is! md.Element || row.tag != 'tr') continue;
        final cells = <Widget>[];
        for (final cell in row.children ?? []) {
          if (cell is! md.Element) continue;
          final header = cell.tag == 'th';
          cells.add(
            Padding(
              padding: const EdgeInsets.all(6),
              child: Text.rich(
                TextSpan(
                  style: _base.copyWith(
                    fontWeight: header ? FontWeight.bold : null,
                  ),
                  children: _inline(cell.children ?? [], _base),
                ),
              ),
            ),
          );
        }
        rows.add(TableRow(children: cells));
      }
    }
    if (rows.isEmpty) return const SizedBox.shrink();
    return Table(
      border: TableBorder.all(color: _theme.dividerColor, width: 0.6),
      children: rows,
    );
  }

  List<InlineSpan> _inline(List<md.Node> nodes, TextStyle style) {
    final spans = <InlineSpan>[];
    for (final node in nodes) {
      spans.addAll(_inlineNode(node, style));
    }
    return spans;
  }

  List<InlineSpan> _inlineNode(md.Node node, TextStyle style) {
    if (node is md.Text) {
      return [TextSpan(text: node.text, style: style)];
    }
    if (node is! md.Element) return const [];

    switch (node.tag) {
      case 'strong':
        return _inline(
          node.children ?? [],
          style.copyWith(fontWeight: FontWeight.bold),
        );
      case 'em':
        return _inline(
          node.children ?? [],
          style.copyWith(fontStyle: FontStyle.italic),
        );
      case 'del':
        return _inline(
          node.children ?? [],
          style.copyWith(decoration: TextDecoration.lineThrough),
        );
      case 'code':
        return [
          TextSpan(
            text: node.textContent,
            style: style.copyWith(
              fontFamily: 'monospace',
              backgroundColor: _theme.colorScheme.surfaceContainerHighest,
            ),
          ),
        ];
      case 'a':
        return _inline(
          node.children ?? [],
          style.copyWith(
            color: _theme.colorScheme.primary,
            decoration: TextDecoration.underline,
          ),
        );
      case 'u':
        return _inline(
          node.children ?? [],
          style.copyWith(decoration: TextDecoration.underline),
        );
      case 'color':
        final hex = node.attributes['color'] ?? '#000000';
        return _inline(
          node.children ?? [],
          style.copyWith(color: _parseHex(hex)),
        );
      case 'math_inline':
        final tex = inlineTex(node.textContent);
        if (tex.isEmpty) return const [];
        return [
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 1),
              child: Math.tex(
                tex,
                mathStyle: MathStyle.text,
                textStyle: style,
                onErrorFallback: (error) =>
                    Text(tex, style: style.copyWith(fontFamily: 'monospace')),
              ),
            ),
          ),
        ];
      case 'br':
        return const [TextSpan(text: '\n')];
      case 'img':
        return [TextSpan(text: node.attributes['alt'] ?? '', style: style)];
      case 'sup':
        return [
          WidgetSpan(
            alignment: PlaceholderAlignment.top,
            child: Text(
              node.textContent,
              style: style.copyWith(fontSize: (style.fontSize ?? 16) * 0.72),
            ),
          ),
        ];
      default:
        return _inline(node.children ?? [], style);
    }
  }

  Color _parseHex(String hex) {
    final cleaned = hex.replaceFirst('#', '');
    final value = int.tryParse('FF$cleaned', radix: 16);
    return value == null ? const Color(0xFF000000) : Color(value);
  }
}

/// Removes delimiter leftovers / blockquote markers that break the TeX parser.
String sanitizeTex(String input) {
  return input
      .split('\n')
      .map((line) => line.replaceFirst(RegExp(r'^\s*>\s?'), ''))
      .join(' ')
      .replaceAll(r'$', '')
      .trim();
}

/// TeX for inline math. LaTeX shrinks fractions to script size inline, which
/// becomes unreadable in notes, so render them as `\dfrac` (display-size).
String inlineTex(String input) {
  final tex = sanitizeTex(input);
  return tex.replaceAllMapped(RegExp(r'\\frac(?![a-zA-Z])'), (_) => r'\dfrac');
}

/// OCR sometimes emits LaTeX commands without `$...$` delimiters. Wrap those
/// bare runs so they render as math instead of leaking `\underline{a}` as text.
String plainifyBareLatex(String input) {
  final out = StringBuffer();
  var i = 0;

  while (i < input.length) {
    final c = input[i];

    // Leave properly delimited inline math untouched.
    if (c == r'$') {
      final end = input.indexOf(r'$', i + 1);
      if (end == -1) {
        out.write(input.substring(i));
        break;
      }
      out.write(input.substring(i, end + 1));
      i = end + 1;
      continue;
    }

    if (c != r'\') {
      out.write(c);
      i++;
      continue;
    }

    final start = i;
    i++;
    while (i < input.length) {
      final ch = input[i];
      if (ch.codeUnitAt(0) > 0x7F) break; // Bengali / other scripts
      if (ch == r'\') {
        i++;
        while (i < input.length && _isAsciiLetter(input[i])) {
          i++;
        }
        continue;
      }
      if (ch == ' ' || ch == '\t') {
        var j = i;
        while (j < input.length && (input[j] == ' ' || input[j] == '\t')) {
          j++;
        }
        if (j >= input.length) {
          i = j;
          break;
        }
        final next = input[j];
        if (next.codeUnitAt(0) > 0x7F) break;
        if (_startsMathToken(next)) {
          i = j;
          continue;
        }
        if (_isAsciiLetter(next)) {
          var k = j;
          while (k < input.length && _isAsciiLetter(input[k])) {
            k++;
          }
          if (k - j == 1) {
            // Single-letter variable, e.g. `t \vec{b}`.
            i = j;
            continue;
          }
        }
        break;
      }
      if (_isAsciiLetter(ch) ||
          _isDigit(ch) ||
          r'{}[]()+-*/=<>.,;:|^_!%'.contains(ch)) {
        i++;
        continue;
      }
      break;
    }

    // Keep trailing punctuation outside the math run.
    var end = i;
    while (end > start && ' \t;:,'.contains(input[end - 1])) {
      end--;
    }
    final run = input.substring(start, end);
    if (run.length <= 1 || run == r'\\') {
      out.write(input.substring(start, i));
    } else {
      out.write('\$$run\$');
      out.write(input.substring(end, i));
    }
  }
  return out.toString();
}

bool _isAsciiLetter(String ch) {
  final c = ch.codeUnitAt(0);
  return (c >= 65 && c <= 90) || (c >= 97 && c <= 122);
}

bool _isDigit(String ch) {
  final c = ch.codeUnitAt(0);
  return c >= 48 && c <= 57;
}

bool _startsMathToken(String ch) =>
    _isDigit(ch) || r'\{}[]()+-*/=<>^_|,.;:!%'.contains(ch);

class MathSegment {
  final bool isMath;
  final String text;
  const MathSegment(this.isMath, this.text);
}

/// Splits note text into plain-Markdown and display-math segments.
/// Handles `$$...$$` on one line, across lines, and inside `>` quotes.
/// Stray or empty `$$$$` is dropped instead of leaking into the page.
List<MathSegment> splitDisplayMath(String input) {
  final result = <MathSegment>[];
  final buffer = StringBuffer();
  var i = 0;
  const delimiter = r'$$';

  while (i < input.length) {
    final start = input.indexOf(delimiter, i);
    if (start == -1) {
      buffer.write(input.substring(i));
      break;
    }
    buffer.write(input.substring(i, start));
    final end = input.indexOf(delimiter, start + delimiter.length);
    if (end == -1) {
      buffer.write(input.substring(start));
      break;
    }
    final tex = sanitizeTex(input.substring(start + delimiter.length, end));
    if (buffer.isNotEmpty) {
      result.add(MathSegment(false, buffer.toString()));
      buffer.clear();
    }
    if (tex.isNotEmpty) {
      result.add(MathSegment(true, tex));
    }
    i = end + delimiter.length;
  }
  if (buffer.isNotEmpty) {
    result.add(MathSegment(false, buffer.toString()));
  }
  return result;
}

class InlineMathSyntax extends md.InlineSyntax {
  InlineMathSyntax() : super(r'\$([^$\n]+?)\$');

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final tex = inlineTex(match[1]!);
    if (tex.isEmpty) return false;
    parser.addNode(md.Element.text('math_inline', tex));
    return true;
  }
}

class UnderlineSyntax extends md.InlineSyntax {
  UnderlineSyntax() : super(r'\+\+(.+?)\+\+');

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    parser.addNode(md.Element.text('u', match[1]!));
    return true;
  }
}

class ColorSyntax extends md.InlineSyntax {
  ColorSyntax() : super(r'<c:(#[0-9a-fA-F]{6})>(.+?)</c>');

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final element = md.Element.text('color', match[2]!);
    element.attributes['color'] = match[1]!;
    parser.addNode(element);
    return true;
  }
}
