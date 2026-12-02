//
//  ImageStitcher.swift
//  AIExpenseTracker
//

import UIKit

enum ImageStitcher {
    /// Joins several scanned pages of one long receipt into a single tall image.
    static func stackVertically(_ images: [UIImage]) -> UIImage? {
        guard let first = images.first else { return nil }
        guard images.count > 1 else { return first }

        let width = images.map { $0.size.width }.max() ?? first.size.width
        guard width > 0 else { return nil }

        let sized: [(image: UIImage, size: CGSize)] = images.map { image in
            let scale = width / max(image.size.width, 1)
            return (image, CGSize(width: width, height: image.size.height * scale))
        }
        let totalHeight = sized.reduce(CGFloat(0)) { $0 + $1.size.height }

        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: width, height: totalHeight), format: format).image { _ in
            var y: CGFloat = 0
            for entry in sized {
                entry.image.draw(in: CGRect(x: 0, y: y, width: entry.size.width, height: entry.size.height))
                y += entry.size.height
            }
        }
    }
}
