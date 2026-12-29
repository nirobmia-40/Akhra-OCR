// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:akhra_app/models/note.dart';
import 'package:akhra_app/screens/result_screen.dart';
import 'package:akhra_app/widgets/markdown_math.dart';

void main() {
  test('splitDisplayMath extracts math and drops empty/stray delimiters', () {
    final segments = splitDisplayMath(r'plain $$x^2 + 1$$ tail $$$$ end');
    final math = segments.where((s) => s.isMath).toList();
    expect(math.length, 1);
    expect(math.single.text, r'x^2 + 1');
    // No stray $$ should leak into the rendered Markdown text.
    final plain = segments.where((s) => !s.isMath).map((s) => s.text).join();
    expect(plain.contains(r'$$'), isFalse);
  });

  test('sanitizeTex strips blockquote markers and dollar signs', () {
    expect(sanitizeTex('> \\frac{a}{b}\n> \$x\$'), r'\frac{a}{b} x');
  });

  test('inline fractions render at full size (\\dfrac)', () {
    expect(inlineTex(r'x=\frac{a}{b}'), r'x=\dfrac{a}{b}');
    expect(inlineTex(r'x=\dfrac{a}{b}'), r'x=\dfrac{a}{b}');
  });

  test('bare LaTeX without dollar signs is wrapped automatically', () {
    expect(
      plainifyBareLatex(r'\underline{a}, \underline{b} vector'),
      r'$\underline{a}, \underline{b}$ vector',
    );
    expect(
      plainifyBareLatex(r'existing $\frac{a}{b}$ stays'),
      r'existing $\frac{a}{b}$ stays',
    );
    expect(
      plainifyBareLatex(r'\vec{a} \cdot \vec{b} = 0'),
      r'$\vec{a} \cdot \vec{b} = 0$',
    );
  });

  test('preview body does not duplicate the auto title', () {
    final note = Note.create(text: 'My heading\n\nFirst bullet\n\nSecond');
    expect(note.title, 'My heading');
    expect(note.bodyWithoutTitle, 'First bullet\n\nSecond');

    note.title = 'Custom title';
    expect(note.bodyWithoutTitle, note.text);
  });

  test('note titles never contain raw LaTeX', () {
    final note = Note.create(
      text: r'\underline{a}, \underline{b}, \underline{c} vector তিনটি একই',
    );
    expect(note.title, 'a, b, c vector তিনটি একই');
    expect(note.title.contains(r'\'), isFalse);

    expect(plainTitleFrom(r'$$\frac{x-a_1}{b_1}$$'), 'x-a1/b1');
    expect(plainTitleFrom(r'\vec{A} \cdot \vec{B} = 0'), 'A · B = 0');
    expect(
      Note.cleanStoredTitle(r'\underline{p}, \underline{q} vector'),
      'p, q vector',
    );
  });

  testWidgets('result screen never shows raw LaTeX in the title', (
    tester,
  ) async {
    final note = Note(
      id: 'n1',
      title: Note.cleanStoredTitle(
        r'\underline{a}, \underline{b}, \underline{c} vector',
      ),
      text: r'$$\frac{a}{b}$$',
      subject: 'Math',
      createdAt: DateTime(2026, 12, 12),
      updatedAt: DateTime(2026, 12, 12),
    );

    await tester.pumpWidget(MaterialApp(home: ResultScreen(note: note)));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.textContaining(r'\underline'), findsNothing);
  });

  testWidgets('blockquote + callout + display math do not crash', (
    tester,
  ) async {
    const data = r'''
> **📌 Important:**
> $$
> 1 + \cos 2x = 2\cos^{2}x
> $$

$$$$

- $\sin 2x = 2\sin x\cos x$
''';

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: MarkdownMath(data: data)),
        ),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.textContaining('Parser Error'), findsNothing);
    expect(find.textContaining(r'$$'), findsNothing);
  });

  testWidgets('MarkdownMath renders fractions, inline and display math', (
    tester,
  ) async {
    const data = '''
# Math notes

Fraction: \$\\frac{3}{4} + \\frac{1}{2} = \\frac{5}{4}\$

Equation: \$x^{2} + 5x + 6 = 0\$

\$\$
\\frac{a}{b}
\$\$

> **Important:** remember this formula
''';

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: MarkdownMath(data: data)),
        ),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.byType(MarkdownMath), findsOneWidget);
  });

  testWidgets('ResultScreen shows a saved note with its title', (tester) async {
    final note = Note.create(
      text: 'Fraction: \$\\frac{1}{2}\$\n\n> quote',
      subject: 'Math',
    );

    await tester.pumpWidget(MaterialApp(home: ResultScreen(note: note)));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text(note.title), findsWidgets);
  });
}
