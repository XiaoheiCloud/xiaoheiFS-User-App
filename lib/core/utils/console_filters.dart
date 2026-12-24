bool expiresSoon(Map<String, dynamic> instance, {DateTime? now}) {
  final raw = instance['expire_at'] ?? instance['ExpireAt'];
  final epoch = int.tryParse('$raw');
  final date = epoch == null
      ? DateTime.tryParse('$raw')
      : DateTime.fromMillisecondsSinceEpoch(
          epoch > 1000000000000 ? epoch : epoch * 1000,
        );
  final start = now ?? DateTime.now();
  return date != null &&
      !date.isBefore(start) &&
      date.isBefore(start.add(const Duration(days: 7)));
}

bool isActiveTicket(Map<String, dynamic> ticket) =>
    (ticket['status'] ?? ticket['Status']) != 'closed';
