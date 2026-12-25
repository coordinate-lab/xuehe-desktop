// 从这台 Mac 自己下载的苹果航拍里取一帧，裁成雪河的壁纸：swift 取壁纸.swift 输出.heic
import AVFoundation
import CoreImage

let id = "DAD82DCE-F3AE-4AEC-8A79-1694D412FC0A.mov"
let places = [
  NSHomeDirectory() + "/Library/Application Support/com.apple.wallpaper/aerials/videos/",
  "/Library/Application Support/com.apple.idleassetsd/Customer/4KSDR240FPS/",
]
guard let film = places.map({ $0 + id }).first(where: FileManager.default.isReadableFile) else {
  print("""
    还差一段苹果的航拍视频（约 1 GB，系统自带的动态壁纸）：
      1. 打开“系统设置 → 墙纸”，在“自然景观”里找到“俯瞰优胜美地”，点一下，等它下载完。
         缩略图是一片雪地，中间一条弯弯的深色的河。
      2. 回来重新运行 ./安装.sh。
    """)
  exit(1)
}

let g = AVAssetImageGenerator(asset: AVURLAsset(url: URL(fileURLWithPath: film)))
g.requestedTimeToleranceBefore = .zero; g.requestedTimeToleranceAfter = .zero
// 河道是在这一帧、这个裁法上量出来的，改了时间或裁切，水面就对不上岸
let shot = CIImage(cgImage: try await g.image(at: CMTime(value: 56016, timescale: 1000)).image)
let wide = shot.applyingFilter("CILanczosScaleTransform", parameters: ["inputScale": 1964 / shot.extent.height])
let wall = wide.cropped(to: CGRect(x: 452, y: 0, width: 3024, height: 1964)).transformed(by: .init(translationX: -452, y: 0))
let rgb = CGColorSpace(name: CGColorSpace.sRGB)!
try CIContext().writeHEIFRepresentation(
  of: wall, to: URL(fileURLWithPath: CommandLine.arguments[1]), format: .RGBA8, colorSpace: rgb,
  options: [kCGImageDestinationLossyCompressionQuality as CIImageRepresentationOption: 0.9])
print("壁纸已生成")
