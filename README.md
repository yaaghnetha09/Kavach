# Kavach

A safety companion for late night commutes, built natively for iOS with SwiftUI.

Kavach plans the safest route before a trip, watches the trip while it is under way, and alerts trusted contacts when something goes wrong.

<p>
  <img src="docs/screens/welcome.jpg" width="240" alt="Welcome screen">
  <img src="docs/screens/home.jpg" width="240" alt="Home screen">
  <img src="docs/screens/route.jpg" width="240" alt="Safest and fastest routes">
</p>
<p>
  <img src="docs/screens/checkin.jpg" width="240" alt="30 second check in">
  <img src="docs/screens/sos.jpg" width="240" alt="SOS screen">
  <img src="docs/screens/community.jpg" width="240" alt="Community safety reports">
</p>

## Features

- **Safest route.** Each candidate route is sampled every 50 m and scored by a K-Means risk model over 2,500 micro zones. You see the safest and the fastest option side by side.
- **Trip monitoring.** A check in prompt appears when the cab is more than 350 m off the planned route, or stops for 180 s in a high risk zone.
- **30 second check in.** If the prompt is not answered, the app raises an SOS and shares the live location with up to five trusted contacts.
- **Hands free triggers.** The wake phrase "Code Red Kavach" raises an SOS. Three firm shakes start a fake incoming call. A check in timer covers 10, 15 or 30 minutes.
- **Community reports.** People report poor lighting, deserted stretches and verified safe spots. A nightly update folds the reports into the risk map, and routes change with it.
- **Safety assistant.** Short answers on zero FIR, helplines, commuter rights, de-escalation and first aid.

## How routes are scored

Each route gets a score, and the lowest score is recommended:

```
J = α × time ÷ longest time + (1 − α) × mean risk
```

`α` is the weight given to time. It is 0.35 by default, so safety counts for more, and a slider in the route planner changes it.

## Run it

1. Open `Kavach.xcodeproj` in Xcode 27 or later.
2. Pick the `Kavach` scheme and an iPhone simulator on iOS 27.
3. Press Run.

The app needs no network, API keys or packages.

## Project layout

| Folder | Contents |
| --- | --- |
| `Kavach/Engine` | The street graph, the K-Means risk model and the router |
| `Kavach/Model` | App state, the trip monitor and the starting data |
| `Kavach/UI` | SwiftUI screens and the offline map, drawn with Canvas |
| `KavachTests` | Unit tests for the engine and the app logic |

## Tests

`KavachTests` has 226 unit tests. They cover the geometry helpers, the street graph, the K-Means risk model, the router, the trip monitor, check ins and SOS, the fake call and shake detector, community reports, the assistant and the formatting helpers.

Run them in Xcode with Product > Test on the `Kavach` scheme.

## Current state

This build is a working prototype.

- **Runs on the phone:** route scoring, the risk model, the off route and stop rules, and the map update.
- **Simulated:** the map is a generated city, not live map data. Sign in, messages to contacts, the microphone, the motion sensor signal and phone calls are stand-ins.
- **Fast clock:** trips play at 20 times real speed. The "Test detour" and "Test stop" buttons on the trip screen trigger the alerts.

## License

Released under the MIT License. See [LICENSE.md](LICENSE.md).
