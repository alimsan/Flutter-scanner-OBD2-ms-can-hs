/// Arah komunikasi pada layar Raw Terminal ELM327.
enum LogDirection {
  tx('>'),
  rx('<'),
  info('*'),
  error('!');

  const LogDirection(this.prefix);

  final String prefix;
}

/// Satu baris log komunikasi TX/RX/Info/Error di Raw Terminal.
class TerminalLogEntry {
  const TerminalLogEntry({
    required this.timestamp,
    required this.direction,
    required this.message,
  });

  final DateTime timestamp;
  final LogDirection direction;
  final String message;

  String get timeLabel {
    final h = timestamp.hour.toString().padLeft(2, '0');
    final m = timestamp.minute.toString().padLeft(2, '0');
    final s = timestamp.second.toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  String get formattedLine => '[$timeLabel] ${direction.prefix} $message';
}
