<p align="center"><img src="docs/icon.png" width="160" alt="iPetanque app icon"></p>

# ⚪ iPetanque

> Steel boules, a wooden jack and the dust of the village square. The old game the French brought to the Algarve, back in your hand, for iPhone and iPad.

[![Report Bug](https://img.shields.io/badge/Report-Bug-red)](https://github.com/VidiPT89/iPetanque/issues) [![Request Feature](https://img.shields.io/badge/Request-Feature-blue)](https://github.com/VidiPT89/iPetanque/issues)

<p align="center">
  <img src="docs/screenshots/home.png" width="230" alt="Home screen">
  <img src="docs/screenshots/match.png" width="230" alt="A match on the village square">
  <img src="docs/screenshots/measure.png" width="230" alt="Measuring the point">
</p>

## ✨ Features

- ✅ Pétanque by the real rules: the team without the point plays, one point for every boule closer than the rival's best, first to 13
- ✅ Three formats: **Singles**, **Doubles** and **Triples**, against a rival or with two players on the same device
- ✅ Three lengths: first to 13, first to 7, or a single end for a two-minute game
- ✅ Four throws: **Roll**, **Half lob**, **High lob** and **Shot**, pulled back and released, with a landing mark, a short aim line and a touch of spin
- ✅ Steel that behaves like steel: flight, bounce, roll and collisions with real mass, and a carreau when you hit a boule dead on
- ✅ Five terrains, each with its own ground, light and sound: Village Square, Town Garden, Beach at Dusk, Pine Wood and a Provence Boulodrome
- ✅ A rival that plays by the same rules and the same physics, in three levels: Beginner, Club Player and Champion
- ✅ Four rivals with their own taste: Sr. Joaquim keeps the jack close, Ti Chico shoots at everything, Dona Odete points with patience and Marcel does it all
- ✅ Slow-motion replay of your carreaux and of the boule that wins the match, which you can skip or turn off
- ✅ A tape measure that comes out when two boules are too close to call
- ✅ A live lens from above, centred on the jack, that shows who holds the point while you aim; tap it for the full view
- ✅ After every boule, how far it stopped from the jack, and a faint trail behind each boule in flight
- ✅ Academy: one lesson for each throw, explaining when to use it and how it is done, with a five-attempt exercise where every attempt is explained (short, long, left, right, on the fly, carreau)
- ✅ Training workshops for pointing, shooting and the carreau, scored in stars
- ✅ Play of the Day: one seeded situation per calendar day, the same on every device, with a streak of days and a card to share how many tries it took
- ✅ Algarve Tournament: knockout rounds across the terrains, with a cup at the end
- ✅ Twelve sets of boules to unlock, all drawn in code; they are cosmetic and never change the throw
- ✅ A short opening presentation where the app icon springs up after the boule strikes the jack, then straight into the home screen
- ✅ Language in Settings: Português (PT-PT), English, Français and Español, independent of the system language
- ✅ Dark mode, Light mode and System mode, in Settings
- ✅ Colour identity taken from [ividi.dev](https://ividi.dev/): burnt orange, amber and near-black
- ✅ Synthesised sound (no audio files) and haptic feedback, both optional
- ✅ VoiceOver labels, Reduce Motion support, and layouts for iPhone and iPad
- ✅ Offline play, no accounts, no ads and no analytics

## 🛠️ Tech Stack

| Category     | Technology                                           |
| ------------ | ---------------------------------------------------- |
| Language     | Swift                                                |
| UI           | SwiftUI                                              |
| Game scene   | SpriteKit                                            |
| Architecture | Observation, with a UI-free, fixed-step rules engine |
| Physics      | Custom engine at 120 steps per second                |
| Audio        | AVAudioEngine, synthesised, no audio files           |
| Haptics      | UIKit feedback generators                            |
| Storage      | UserDefaults, on device                              |
| Project      | XcodeGen                                             |
| Min. iOS     | 17.0, iPhone and iPad                                |

## 🚀 Quick Start

**Requirements:** Xcode 15 or later, iOS 17 or later.

1. Clone the repository:

   ```bash
   git clone https://github.com/VidiPT89/iPetanque.git
   cd iPetanque
   ```

2. Open the project:

   ```bash
   open iPetanque.xcodeproj
   ```

3. Select the `iPetanque` scheme and run with `⌘R`.

For a physical device, set your own team in `DEVELOPMENT_TEAM` in `project.yml` (then `xcodegen generate`) or under Signing & Capabilities.

To build without signing:

```bash
xcodebuild -project iPetanque.xcodeproj -scheme iPetanque \
  -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build
```

## 📖 Usage

From home, swipe to a terrain, then tap **Play** or pick a mode. Choose Singles, Doubles or Triples, the length (13, 7 or one end), and your rival: Sr. Joaquim, Ti Chico, Dona Odete or Marcel.

The team that wins the toss throws the jack, then the first boule. Pick a throw (**Roll**, **Half lob**, **High lob** or **Shot**), touch the circle, pull back and release: the direction of the pull aims, its length sets the power, and the mark on the ground shows where the boule will land. After that, whoever does not hold the point plays, until they take it or run out of boules. When every boule is on the ground, the closest team scores one point for each boule nearer the jack than the rival's best. First to 13 wins.

Tap **Measure** at any time for the view from above. **Pause** shows the rules of the mode and lets you resume, save and leave, restart or abandon. **Academy** has one lesson per throw: read when and how to use it, then practise it on the ground with that throw only, and see why each attempt scored what it did. **Training** has workshops for pointing, shooting and the carreau. **Play of the Day** is one seeded situation for the calendar day; when you finish, **Share** sends a card with your result wherever you choose. **Algarve Tournament** takes you through the terrains to the cup. **Collection** shows every set of boules you have opened; tap one to play with it. **Records** keeps matches, wins, losses, carreaux and the daily streak on the device. **Settings** is where you choose Português (PT-PT), English, Français or Español, and Dark, Light or System appearance, plus sound, haptics, match length, throw sensitivity, the aim line, the hand for the pause button and slow-motion replays.

## 🧪 Testing

The engine, rules, rival, storage and text catalogue are tested on macOS, without a simulator:

```bash
./scripts/test.sh
```

The checks cover flight, bounce and roll on every terrain, collisions and the carreau, the order of play, equal distances, scoring, void ends, a dead jack and dead boules, the rival at each level and its temperament, the daily situation for a given date, old saves, and that every user-facing string exists in all four languages.

In Xcode, `⌘U` runs those same tests plus interface tests on the simulator: the opening presentation, starting, pausing and leaving a match, a real pull and release on the terrain, playing again after a match, the replay of a carreau, sharing the Play of the Day, switching language and appearance, the collection and records on a fresh install, an academy lesson, the link from the rules to the academy, and landscape on iPad.

## 📄 License

Distributed under the MIT License. See [LICENSE](LICENSE) for details.

## 👨‍💻 Author

**David Arsénio Martins**

🌐 Website: [ividi.dev](https://ividi.dev/)
🐙 GitHub: [@VidiPT89](https://github.com/VidiPT89/)

## 🤝 Contributing

Issues and feature requests are welcome on the [issues page](https://github.com/VidiPT89/iPetanque/issues).

---

<p align="center">Developed by <a href="https://ividi.dev/">David Arsénio Martins</a></p>
<p align="center">If you like this project, consider giving it a ⭐</p>
