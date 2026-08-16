import Foundation
import Vision
import UIKit
import RoboticsProtocol

enum ImageClassifierError: Error {
    case decodeFailed
}

/// Wraps Vision's built-in image classifier. No CoreML model file needed —
/// `VNClassifyImageRequest` ships with iOS.
actor ImageClassifier {
    private static let topN = 5

    func classify(jpeg: Data) async throws -> ClassificationResult {
        guard let image = UIImage(data: jpeg), let cgImage = image.cgImage else {
            throw ImageClassifierError.decodeFailed
        }
        return try await withCheckedThrowingContinuation { continuation in
            let request = VNClassifyImageRequest { request, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                let observations = (request.results as? [VNClassificationObservation]) ?? []
                let labels = observations
                    .filter { $0.confidence > 0.1 }
                    .prefix(Self.topN)
                    .map { ClassificationResult.Label(identifier: $0.identifier, confidence: $0.confidence) }
                continuation.resume(returning: ClassificationResult(labels: Array(labels)))
            }
            let handler = VNImageRequestHandler(cgImage: cgImage, orientation: .up)
            do {
                try handler.perform([request])
            } catch {
                continuation.resume(throwing: error)
            }
        }
    }
}
