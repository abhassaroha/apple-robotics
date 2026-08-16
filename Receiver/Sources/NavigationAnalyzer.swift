import Foundation
import Vision
import UIKit
import CoreImage
import RoboticsProtocol

/// Produces a `NavigationHint` from an incoming video frame.
///
/// v1 strategy: run `VNGenerateAttentionBasedSaliencyImageRequest` and look at where
/// the salient region falls relative to the frame center to pick `left` / `right` / `forward`,
/// using the saliency area as a proxy for "obstacle close → back".
///
/// This is intentionally a placeholder — swap in a CoreML model later by replacing
/// `analyze(_:)` without touching the call site in `ReceiverModel`.
actor NavigationAnalyzer {
    private var inFlight = false

    func hint(forJPEG jpeg: Data) async -> NavigationHint? {
        if inFlight { return nil }
        inFlight = true
        defer { inFlight = false }

        guard let image = UIImage(data: jpeg), let cgImage = image.cgImage else { return nil }
        return await Self.analyze(cgImage)
    }

    private static func analyze(_ cgImage: CGImage) async -> NavigationHint? {
        await withCheckedContinuation { continuation in
            let request = VNGenerateAttentionBasedSaliencyImageRequest { request, _ in
                let observation = (request.results as? [VNSaliencyImageObservation])?.first
                continuation.resume(returning: Self.hint(from: observation, frameSize: CGSize(width: cgImage.width, height: cgImage.height)))
            }
            let handler = VNImageRequestHandler(cgImage: cgImage, orientation: .up)
            do {
                try handler.perform([request])
            } catch {
                continuation.resume(returning: nil)
            }
        }
    }

    private static func hint(from observation: VNSaliencyImageObservation?, frameSize: CGSize) -> NavigationHint? {
        guard let observation, let salientObjects = observation.salientObjects, !salientObjects.isEmpty else {
            return .forward // no salient blocker → keep going
        }
        let union = salientObjects
            .map(\.boundingBox)
            .reduce(salientObjects[0].boundingBox) { $0.union($1) }

        // boundingBox is in normalized [0,1] coords, origin lower-left.
        let area = union.width * union.height
        if area > 0.6 {
            return .back
        }
        let centerX = union.midX
        if centerX < 0.35 {
            return .right // obstacle on left → veer right
        } else if centerX > 0.65 {
            return .left
        } else {
            return area > 0.3 ? .back : .forward
        }
    }
}
