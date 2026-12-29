class Note {
  final String id;
  String title;
  String text;
  String subject;
  final DateTime createdAt;
  DateTime updatedAt;
  bool bookmarked;

  Note({
    required this.id,
    required this.title,
    required this.text,
    required this.subject,
    required this.createdAt,
    required this.updatedAt,
    this.bookmarked = false,
  });

  factory Note.create({required String text, String subject = 'General'}) {
    final now = DateTime.now();
    return Note(
      id: now.microsecondsSinceEpoch.toString(),
      title: _titleFrom(text),
      text: text,
      subject: subject,
      createdAt: now,
      updatedAt: now,
    );
  }

  static String _titleFrom(String text) {
    for (final line in text.split('\n')) {
      final clean = plainTitleFrom(line);
      if (clean.isNotEmpty) {
        return clean.length > 60 ? '${clean.substring(0, 60)}…' : clean;
      }
    }
    return 'Untitled note';
  }

  /// Cleans a stored title that may still contain LaTeX/Markdown
  /// (titles saved by older versions were built from raw note text).
  static String cleanStoredTitle(String title) {
    if (!title.contains(r'\')) return title;
    final clean = plainTitleFrom(title);
    return clean.isEmpty ? 'Untitled note' : clean;
  }

  /// True when [title] is still the auto-generated one from the first line,
  /// so the preview can avoid showing the same line twice.
  bool get titleDuplicatesFirstLine => title == _titleFrom(text);

  /// Note text with the auto-title's first line removed (preview/share/PDF).
  String get bodyWithoutTitle {
    if (!titleDuplicatesFirstLine) return text;
    final lines = text.split('\n');
    var first = -1;
    for (var i = 0; i < lines.length; i++) {
      if (plainTitleFrom(lines[i]).isNotEmpty) {
        first = i;
        break;
      }
    }
    if (first == -1) return text;
    final rest = [...lines]..removeAt(first);
    if (rest.isNotEmpty && rest.first.trim().isEmpty) rest.removeAt(0);
    return rest.join('\n');
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'text': text,
    'subject': subject,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
    'bookmarked': bookmarked,
  };

  factory Note.fromJson(Map<String, dynamic> json) => Note(
    id: json['id'] as String,
    title: cleanStoredTitle(json['title'] as String? ?? 'Untitled note'),
    text: json['text'] as String? ?? '',
    subject: json['subject'] as String? ?? 'General',
    createdAt: DateTime.parse(json['createdAt'] as String),
    updatedAt: DateTime.parse(
      json['updatedAt'] as String? ?? json['createdAt'] as String,
    ),
    bookmarked: json['bookmarked'] as bool? ?? false,
  );
}

/// Converts one line of Markdown + LaTeX into a readable plain-text title.
/// Used for auto-generated note titles so they never show raw `\frac{}{}`.
String plainTitleFrom(String raw) {
  var s = raw;

  // Environments: \begin{bmatrix} ... \end{bmatrix}
  s = s.replaceAll(RegExp(r'\\(?:begin|end)\s*\{[^{}]*\}'), ' ');

  // \frac{a}{b} -> a/b and \sqrt{x} -> √x
  s = s.replaceAllMapped(
    RegExp(r'\\(?:d?frac|tfrac)\s*\{([^{}]*)\}\s*\{([^{}]*)\}'),
    (m) => '${m[1]}/${m[2]}',
  );
  s = s.replaceAllMapped(RegExp(r'\\sqrt\s*\{([^{}]*)\}'), (m) => '√${m[1]}');

  // Common symbols -> Unicode so titles read naturally.
  const symbols = {
    r'\cdot': '·',
    r'\times': '×',
    r'\div': '÷',
    r'\pm': '±',
    r'\leq': '≤',
    r'\geq': '≥',
    r'\neq': '≠',
    r'\approx': '≈',
    r'\infty': '∞',
    r'\rightarrow': '→',
    r'\to': '→',
  };
  symbols.forEach((tex, symbol) => s = s.replaceAll(tex, symbol));

  // Drop the remaining commands but keep their braced content:
  // \underline{a} -> {a} -> a
  s = s.replaceAll(RegExp(r'\\[a-zA-Z]+\*?'), '');

  // Leftover \, \; \\ (line breaks), braces and dollar delimiters.
  s = s.replaceAll('\\', ' ');
  s = s.replaceAll(RegExp(r'[{}$]'), '');

  // Footnotes and Markdown markers.
  s = s.replaceAll(RegExp(r'\[\^[^\]]*\]'), ' ');
  s = s.replaceAll(RegExp(r'^\s*#{1,6}\s*'), '');
  s = s.replaceAll(RegExp(r'^\s*>\s?'), '');
  s = s.replaceAll(RegExp(r'^\s*(?:[-*+]|\d+[.)])\s+'), '');
  s = s.replaceAll(RegExp(r'[*_`]'), '');

  return s.replaceAll(RegExp(r'\s+'), ' ').trim();
}
