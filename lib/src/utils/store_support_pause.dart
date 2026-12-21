class StoreSupportPause {
  StoreSupportPause.fromStore(Map<String, dynamic>? store)
    : reason = store?['pauseReason']?.toString().trim() ?? '',
      until = DateTime.tryParse('${store?['pausedUntil'] ?? ''}')?.toLocal();

  final String reason;
  final DateTime? until;

  // The owner API only returns a reason while the pause is effective.
  // Refresh at expiry instead of trusting the phone's clock to lift it.
  bool get active => reason.isNotEmpty;

  String get message {
    if (!active) return '';
    if (until == null) {
      return 'Pausado por soporte sin fecha de término: $reason';
    }
    final date = until!;
    final now = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    final day =
        date.year == now.year && date.month == now.month && date.day == now.day
        ? ''
        : ' del ${two(date.day)}/${two(date.month)}/${date.year}';
    return 'Pausado por soporte hasta las ${two(date.hour)}:${two(date.minute)}$day: $reason';
  }
}
