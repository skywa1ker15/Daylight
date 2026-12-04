import '../../../core/domain/dates.dart';

/// Calm, original lines for the Today screen. Bundled locally (never fetched)
/// and rotated deterministically by date, so everyone sees one line per day
/// and the same line all day long.
const List<String> kDailyMotivations = [
  'Small steps, taken gently, still move you forward.',
  'You don\'t need a perfect day. Just a present one.',
  'Begin where you are. That is always enough.',
  'Consistency is quiet. Let it be quiet today.',
  'One kept promise to yourself is a good day\'s work.',
  'Slow is fine. Stopped is fine. Starting again is everything.',
  'Make room for what matters, and let the rest wait.',
  'Today is a fresh page. Write one honest line.',
  'Progress hides in ordinary moments. Look for it.',
  'Care for your future self with one small choice now.',
  'Rest is part of the rhythm, not a break from it.',
  'Do the next small thing. Then breathe.',
  'You are allowed to grow at your own pace.',
  'A calm mind makes simple things easy.',
  'Habits are votes for the person you\'re becoming.',
  'Let today be lighter than you expected.',
  'Finish one thing well before reaching for the next.',
  'The best time to begin was earlier. The next best is now.',
  'Showing up imperfectly still counts as showing up.',
  'Clear the small things and the big ones get clearer.',
  'Be patient with the version of you that is still learning.',
  'Notice what went right. It is usually more than you think.',
  'Gentle routines build steady days.',
  'Choose one priority. Give it your best hour.',
  'Momentum starts with something easy. Start there.',
  'You have done hard things before. This is just today.',
  'A tidy morning invites a focused afternoon.',
  'Protect your energy like you protect your time.',
  'Tiny wins are still wins. Count them.',
  'Let your evening be a soft landing.',
  'Direction matters more than speed.',
  'Today\'s effort is tomorrow\'s ease.',
  'Keep it simple. Keep it kind. Keep going.',
  'Every habit started as a single, slightly awkward try.',
  'There is no streak to protect today, only a day to live well.',
  'Make one choice your future self will thank you for.',
  'A pause is not a failure. It is a reset.',
  'Fill your day with intention, not just activity.',
  'Your pace is valid. Your progress is real.',
  'End the day knowing you showed up for yourself.',
];

/// The motivational line for [date]. Consecutive days get different lines.
String motivationFor(LocalDate date) {
  final days = DateTime.utc(date.year, date.month, date.day).millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;
  return kDailyMotivations[days % kDailyMotivations.length];
}
