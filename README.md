# Apple Robotics

[![Swift](https://img.shields.io/badge/Swift-5.9+-FA7343?logo=swift&logoColor=white)](https://swift.org)
[![iOS](https://img.shields.io/badge/iOS-17.0+-000000?logo=apple&logoColor=white)](https://apple.com/ios)
[![macOS Catalyst](https://img.shields.io/badge/macOS-14.0+-000000?logo=apple&logoColor=white)](https://apple.com/macos)
[![XcodeGen](https://img.shields.io/badge/XcodeGen-Enabled-blue)](https://github.com/yonaskolb/XcodeGen)
[![License](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)

A decentralized, peer-to-peer robotics and edge AI framework built for Apple platforms. **Apple Robotics** connects two Apple devices (e.g., iPhone, iPad, Mac) directly over low-latency peer-to-peer transport (Wi-Fi, Bluetooth, P2P Wi-Fi) with **zero internet, zero server infrastructure, and zero cloud lock-in**.

---

## Architecture Overview

The system divides responsibilities between a lightweight, on-robot sensor client (**Transmitter**) and a high-performance compute host (**Receiver**), coordinated through a strictly typed wire contract (**Shared**).

```
 ┌───────────────────────────┐                 ┌───────────────────────────┐
 │        Transmitter        │                 │         Receiver          │
 │  (Sensor / Robot Client)  │                 │   (ML / Compute Host)     │
 │                           │                 │                           │
 │  • AVCapture (Photo/Video)│  P2P Transport  │  • Vision & CoreML Models │
 │  • Sensor Telemetry       ├────────────────►│  • Gemini Vision API      │
 │  • Multipeer Browser      │ (Low-latency    │  • Multipeer Advertiser   │
 │  • HUD & Result Renderer  │  MPC / WiFi)    │  • Fast Item Indexing     │
 │                           │◄────────────────┤  • Nav Cue Generator      │
 └───────────────────────────┘                 └───────────────────────────┘
               ▲                                             ▲
               └──────────────────────┬──────────────────────┘
                                      │
                         ┌────────────┴────────────┐
                         │      Shared Package     │
                         │  • Wire Protocol        │
                         │  • Inverted Index & Match│
                         │  • PeerService Engine   │
                         └─────────────────────────┘
```

### Components

1. **`Transmitter/` (iOS / Mac Catalyst App)**:
   - Discovers and invites nearby receivers.
   - Captures high-res photos and throttles video frames (~10 fps, JPEG compressed).
   - Displays real-time HUD overlays, navigation vectors, and matching classifications.

2. **`Receiver/` (iOS / Mac Catalyst App)**:
   - Advertises its presence over Bonjour / MultipeerConnectivity.
   - Executes on-device inference using Apple's Vision framework, CoreML, and multimodal LLMs (Gemini Vision).
   - Manages a persistent card/object store with an inverted index for sub-millisecond retrieval.
   - Streams classification, navigation hints, and item matches back to the transmitter.

3. **`Shared/` (Swift Package)**:
   - The single source of truth for all cross-device network envelopes, protocol schemas, and mathematical match algorithms.
   - Independent of UI frameworks; testable via `swift test`.

---

## Operating Modes

| Mode | Transmitter Role | Receiver ML & Logic | Receiver Output |
|---|---|---|---|
| `imageClassify` | Captures & transmits a single JPEG photo | Built-in Apple Vision (`VNClassifyImageRequest`) / CoreML | Top-N labels with confidence ratings |
| `videoNavigate` | Streams throttled live video frames (~10 fps) | Optical flow, depth, and person/obstacle segmentation | Directional vectors: `left`, `right`, `forward`, `back` |
| `generateCatalogue` | Captures game or scene photo | Gemini Vision multimodal symbol extraction | Comprehensive catalog of icons & symbols |
| `createItem` | Captures new card / object set | Object tokenization & inverted index insertion | Registered item ID with extracted features |
| `match` | Captures two cards / scene elements | Sub-millisecond inverted index Jaccard match | Overlapping icon identification & match confidence |

---

## Technical Highlights

- **Zero-Configuration P2P Networking**: Utilizes Apple's `MultipeerConnectivity` framework (`MCSession`) operating seamlessly across Wi-Fi, Bluetooth, and Peer-to-Peer Wi-Fi without needing a router or internet connection.
- **Adaptive Transport Quality**: Control messages, classifications, and item catalogs use reliable transmission (`.reliable`), while high-frequency video frames use loss-tolerant transmission (`.unreliable`) to eliminate head-of-line blocking.
- **Real-Time Frame Dropping**: The inference engine implements an `isAnalyzing` backpressure mechanism—if compute is saturated, stale frames are discarded to ensure navigation decisions are always based on the latest view.
- **Sub-Millisecond Matching Engine**: Features `FastItemMatcher`, an inverted index that achieves microsecond-level Jaccard similarity and object overlap queries over hundreds of visual items.
- **Projective Plane Validation**: Includes `PairwiseValidator` to verify game properties (e.g. Dobble / Spot It finite projective plane axioms: every pair of cards intersects at exactly one symbol).
- **Declarative Project Setup**: Projects are fully specified in YAML via **XcodeGen**. Clean, human-readable specs produce reproducible `.xcodeproj` files with no merge conflicts.

---

## Repository Structure

```
apple-robotics/
├── AppleRobotics.xcworkspace          # Main workspace (always open this)
├── Transmitter/                       # Transmitter iOS/Catalyst App
│   ├── project.yml                     # XcodeGen project specification
│   ├── Sources/                        # CaptureSession, TransmitterModel, Views
│   └── Resources/                      # Info.plist (generated)
├── Receiver/                          # Receiver iOS/Catalyst App
│   ├── project.yml                     # XcodeGen project specification
│   ├── Sources/                        # ML Analyzers, GeminiVisionService, Storage, Views
│   └── Resources/                      # Info.plist (generated)
├── Shared/                             # Shared Swift Package
│   ├── Package.swift
│   ├── Sources/RoboticsProtocol/       # Wire schemas, Envelopes, PeerService, FastItemMatcher
│   └── Tests/RoboticsProtocolTests/    # Serialization, protocol & algorithmic unit tests
├── docs/                              # Technical architecture deep-dives
│   └── item_matching_architecture.md   # Indexing, matching theory, & complexity analysis
├── Makefile                           # Convenience build & run targets
├── task.sh                            # Shell task runner for build, test, and deployment
└── .gitignore                         # Project-specific git ignore rules
```

---

## Prerequisites

- **macOS**: Sonoma 14.0 or later
- **Xcode**: 15.0+ (iOS 17.0+ SDK)
- **XcodeGen**: Installed via Homebrew (`brew install xcodegen`) or local binary
- **Physical Devices**: 2× iOS devices (iPhone/iPad) recommended for testing physical camera capture and live P2P link (Simulators do not support MultipeerConnectivity or camera hardware). Both apps can also run as **Mac Catalyst** targets for desktop prototyping.

---

## Getting Started

### 1. Clone & Regenerate Projects

```bash
git clone https://github.com/your-username/apple-robotics.git
cd apple-robotics

# Generate the .xcodeproj files using XcodeGen
make regen
# or: ./task.sh regen
```

### 2. Run Tests

Verify wire serialization, matching algorithms, and protocol invariants:

```bash
make test
# or: ./task.sh test
```

### 3. Build & Run on Mac (Catalyst Prototyping)

You can launch both apps simultaneously on macOS to test communication and UI flows:

```bash
# Launch both Receiver and Transmitter on Mac Catalyst
make run-all

# Or run individually
make run-receiver
make run-transmitter
```

### 4. Deploy to Physical iOS Devices

Connect an iPhone or iPad and deploy with your team provisioning profile:

```bash
# Deploy Receiver to connected device
./task.sh run-receiver-device

# Deploy Transmitter to connected device
./task.sh run-transmitter-device
```

Or open `AppleRobotics.xcworkspace` in Xcode, select your Team under **Signing & Capabilities**, and run on your target devices.

---

## Wire Protocol & Extensibility

All messages transmitted across the peer link are framed within an `Envelope`:

```swift
public struct Envelope: Codable, Sendable {
    public let protocolVersion: Int
    public let mode: Mode
    public let payload: Payload
}

public enum Payload: Codable, Sendable {
    case imageJPEG(Data)
    case classification(ClassificationResult)
    case videoFrame(jpeg: Data, timestamp: TimeInterval)
    case navigation(NavigationHint)
    case catalogueResult(CatalogueResult)
    case itemResult(ItemDetectionResult)
    case matchResult(MatchCardResult)
}
```

### Adding a New Mode

1. Add a new case to `Mode` in `Shared/Sources/RoboticsProtocol/Mode.swift`.
2. Define the payload struct in `Results.swift` and add a case to `Payload` in `Envelope.swift`.
3. Add a round-trip unit test in `Shared/Tests/RoboticsProtocolTests/`.
4. Implement the sender behavior in `Transmitter/` and the analyzer in `Receiver/`.

---

## Documentation

- [Item Matching & Inverted Index Architecture](docs/item_matching_architecture.md): Deep dive into the fast visual symbol dictionary, Jaccard similarity scoring, and projective plane geometry.

---

## Contributing

Contributions are welcome! Please follow these guidelines:
- Modify `project.yml` rather than hand-editing `.xcodeproj` files.
- Keep wire models inside `Shared/` so both apps stay in sync.
- Ensure `swift test --package-path Shared` passes before submitting a pull request.

---

## License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.
