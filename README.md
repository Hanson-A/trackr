# Trackr

A personal iPhone app for tasks, routines, food, medicine, water, steps and workouts.
SwiftUI, iOS 26 or later. All data stays on the phone.

## Build
GitHub builds it on every push (Actions tab, "Build app"). Open a finished run and
download **Trackr-ipa**. Unzip it to get `Trackr.ipa`.

The IPA is unsigned. AltStore, SideStore or Sideloadly signs it with your Apple ID when
you install it. Free signing lasts 7 days, so it needs refreshing at least weekly.

## Updating
Install the new IPA over the old app. Never delete the app first: that deletes your data.

## Where things are
- `Model.swift` what gets saved
- `Store.swift` the logic
- `Services.swift` steps and reminders
- `Theme.swift` the Lemon, Mono and Dark colours
- `Parts.swift` buttons, switches, ticks and other shared pieces
- `TrackrApp.swift` the app and the glass bottom bar
- `TodayView`, `NutritionView`, `WorkoutsView`, `YouView`, `Sheets` the screens
