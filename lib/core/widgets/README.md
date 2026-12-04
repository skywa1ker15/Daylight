# Daylight design system — usage

Import everything (theme tokens, motion, haptics, components) with one line:

```dart
import 'package:daylight/core/widgets/widgets.dart';
```

## Tokens
- Spacing `Space.xs..xxxl` (4–32), `Space.screen` (20) for page side insets.
- Radii `Radii.sm/md/lg/xl` (12/16/22/28), `Radii.pill`.
- Text `AppText.hero/display/title/headline/body/bodyStrong/caption/label/overline/numeric`
  (no colour baked in; tint with `.copyWith(color: context.dl.textSecondary)`).
- Colours: `context.dl` → `DaylightTheme` (background, glassFill, glassBorder, textPrimary/
  Secondary/Tertiary, accent, accentSoft, accentGradient, success, danger, warning, divider…).
- Motion: `final m = Motion.of(context); duration: m.medium, curve: Motion.standard`.
  Durations are zero under reduced motion — always go through `Motion.of`.
- Haptics: `Haptics.light() / medium() / selection() / success() / warning()`.

## Surfaces
- `GlassCard(child: …)` — default for list items (translucent, **no blur**, cheap).
  `GlassCard(blur: true)` only for hero cards/overlays. `onTap` adds press-scale + haptic;
  `tint: habitColor` washes the fill; `borderColor: dl.accent` marks selection.
- `DaylightListGroup(header: 'Reminders', children: [DaylightListTile(...), DaylightSwitchTile(...)])`
  for settings-style groups.
- `showGlassSheet(context, title: 'New task', builder: (_) => …)` — frosted, keyboard-safe sheet.
- `confirm(context, title:, message:, destructive: true)` → `Future<bool>`.
- `AppSnack.show(context, 'Saved')`, `AppSnack.success(...)`, `AppSnack.error(...)`.

## Screens
- Tab screens (inside the shell): transparent `Scaffold` + scroll view. The floating nav bar is
  the shell's `bottomNavigationBar` with `extendBody`, so `ListView`/`CustomScrollView` get the
  bar's height as bottom padding automatically (use `MediaQuery.paddingOf(context).bottom`
  if you build custom padding).
- Pushed screens: `DaylightPage(title: 'Edit habit', body: ListView(...), bottom: DaylightButton(...))`
  gives the glass back button, large title and a keyboard-safe pinned action.
- Navigate with `context.push(Routes.habitDetail(id))`, `context.go(Routes.today)` (see `app/routes.dart`).

## Components
`DaylightButton` (+ `.secondary/.ghost/.destructive`, `loading`, null `onPressed` = disabled),
`DaylightIconButton`, `PressableScale`, `ProgressRing(value:, child:)`, `AnimatedCheck(checked:, onChanged:, color:)`,
`StreakBadge(count:, unit: 'day'|'week')`, `AnimatedCount`, `SectionHeader`, `EmptyState`,
`DaylightTextField`, `SegmentedPills<T>` (+ `PillSegment(locked: true)` for Plus gating),
`PremiumBadge`, `ColorDot` / `HabitColorPicker`, `IconChoice` / `HabitIconPicker`, `TileIcon`.

Habit icons: persist the key; render with `iconFor(habit.icon)`. Colours: `kHabitColors` (ARGB ints).

## Performance rules
Blur (`BackdropFilter`) is reserved for the nav bar, sheets, dialogs and `GlassCard(blur: true)`
hero cards — never inside long lists. The ambient background is a static painter.
