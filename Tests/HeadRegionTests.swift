import Foundation
import SwiftUI
@testable import HeadacheDiary

@main
struct HeadRegionTests {
    static func main() {
        let front: [(PainArea, CGPoint)] = [
            (.crown, CGPoint(x: 150, y: 45)),
            (.foreheadRight, CGPoint(x: 90, y: 100)),
            (.foreheadCenter, CGPoint(x: 150, y: 100)),
            (.foreheadLeft, CGPoint(x: 210, y: 100)),
            (.templeRight, CGPoint(x: 70, y: 170)),
            (.eyeRight, CGPoint(x: 120, y: 170)),
            (.eyeLeft, CGPoint(x: 180, y: 170)),
            (.templeLeft, CGPoint(x: 230, y: 170)),
            (.jawRight, CGPoint(x: 110, y: 250)),
            (.jawLeft, CGPoint(x: 190, y: 250))
        ]
        let back: [(PainArea, CGPoint)] = [
            (.crown, CGPoint(x: 150, y: 45)),
            (.backUpperLeft, CGPoint(x: 100, y: 115)),
            (.backUpperRight, CGPoint(x: 200, y: 115)),
            (.occipitalLeft, CGPoint(x: 85, y: 200)),
            (.occipitalCenter, CGPoint(x: 150, y: 200)),
            (.occipitalRight, CGPoint(x: 215, y: 200)),
            (.neckLeft, CGPoint(x: 125, y: 320)),
            (.neckRight, CGPoint(x: 175, y: 320))
        ]
        let rect = CGRect(x: 0, y: 0, width: 300, height: 390)
        for (areas, isBack) in [(front, false), (back, true)] {
            for (expected, point) in areas {
                let hits = areas.filter {
                    HeadRegion(area: $0.0, isBack: isBack).path(in: rect).contains(point)
                }
                precondition(hits.count == 1 && hits[0].0 == expected, "Incorrect hit region for \(expected)")
                let scaledPoint = CGPoint(x: point.x / 2, y: point.y / 2)
                precondition(HeadRegion(area: expected, isBack: isBack).path(in: CGRect(x: 0, y: 0, width: 150, height: 195)).contains(scaledPoint))
            }
            precondition(!areas.contains {
                HeadRegion(area: $0.0, isBack: isBack).path(in: rect).contains(CGPoint(x: 10, y: 150))
            })
        }
        let backBoundaryPoints: [(PainArea, CGPoint)] = [
            (.crown, CGPoint(x: 150, y: 20)),
            (.backUpperLeft, CGPoint(x: 48, y: 125)),
            (.occipitalCenter, CGPoint(x: 125, y: 250)),
            (.neckLeft, CGPoint(x: 125, y: 270)),
            (.neckLeft, CGPoint(x: 125, y: 290)),
            (.neckRight, CGPoint(x: 175, y: 290))
        ]
        for (expected, point) in backBoundaryPoints {
            let hits = back.filter { HeadRegion(area: $0.0, isBack: true).path(in: rect).contains(point) }
            precondition(hits.count == 1 && hits[0].0 == expected, "Back hair and neck must not overlap at \(point)")
        }
        precondition(!HeadRegion(area: .occipitalCenter, isBack: true).path(in: rect).contains(CGPoint(x: 150, y: 290)))
        precondition(!HeadRegion(area: .neckLeft, isBack: true).path(in: rect).contains(CGPoint(x: 90, y: 345)))
        print("Head region geometry tests passed")
    }
}
