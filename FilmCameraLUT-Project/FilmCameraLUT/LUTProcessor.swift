//
//  LUTProcessor.swift
//  FilmCameraLUT
//

import UIKit
import CoreImage

public final class LUTProcessor {
    
    public static let shared = LUTProcessor()
    
    private var lutDataCache: [String: (data: Data, dimension: Int)] = [:]
    private let lock = NSLock()
    
    private init() {}
    
    // MARK: - 1. Tạo CIFilter từ ảnh HALD CLUT (Hald 8 = 512x512 -> 64^3)
    public func makeFilter(fromHaldImage haldImage: UIImage, dimension: Int = 64) -> CIFilter? {
        guard let cubeData = convertHaldImageToCubeData(haldImage: haldImage, dimension: dimension) else {
            return nil
        }
        return createColorCubeFilter(with: cubeData, dimension: dimension)
    }
    
    // MARK: - 2. Tạo CIFilter từ file 3D LUT .cube
    public func makeFilter(fromCubeFileAt url: URL) -> CIFilter? {
        lock.lock()
        let filename = url.lastPathComponent
        if let cached = lutDataCache[filename] {
            lock.unlock()
            return createColorCubeFilter(with: cached.data, dimension: cached.dimension)
        }
        lock.unlock()
        
        guard let content = try? String(contentsOf: url, encoding: .utf8),
              let (data, dimension) = parseCubeString(content) else {
            return nil
        }
        
        lock.lock()
        lutDataCache[filename] = (data, dimension)
        lock.unlock()
        
        return createColorCubeFilter(with: data, dimension: dimension)
    }
    
    private func createColorCubeFilter(with data: Data, dimension: Int) -> CIFilter? {
        let filter = CIFilter(name: "CIColorCubeWithColorSpace") ?? CIFilter(name: "CIColorCube")
        filter?.setValue(dimension, forKey: "inputCubeDimension")
        filter?.setValue(data, forKey: "inputCubeData")
        if let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) {
            filter?.setValue(colorSpace, forKey: "inputColorSpace")
        }
        return filter
    }
    
    // MARK: - 3. Thuật toán phân rã Pixel từ ảnh HALD
    private func convertHaldImageToCubeData(haldImage: UIImage, dimension: Int) -> Data? {
        guard let cgImage = haldImage.cgImage else { return nil }
        
        let width = cgImage.width
        let height = cgImage.height
        let totalPixels = dimension * dimension * dimension
        
        guard width * height == totalPixels else {
            print("[LUTProcessor] Error: Hald image resolution (\(width)x\(height)) does not match \(dimension)^3 = \(totalPixels)")
            return nil
        }
        
        let bytesPerPixel = 4
        let bytesPerRow = width * bytesPerPixel
        var rawBytes = [UInt8](repeating: 0, count: width * height * bytesPerPixel)
        
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        
        guard let context = CGContext(
            data: &rawBytes,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else { return nil }
        
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        
        var cubeFloats = [Float](repeating: 0, count: totalPixels * 4)
        var writeIdx = 0
        
        for i in 0..<totalPixels {
            let byteIdx = i * bytesPerPixel
            let r = Float(rawBytes[byteIdx]) / 255.0
            let g = Float(rawBytes[byteIdx + 1]) / 255.0
            let b = Float(rawBytes[byteIdx + 2]) / 255.0
            let a = Float(rawBytes[byteIdx + 3]) / 255.0
            
            cubeFloats[writeIdx]     = r
            cubeFloats[writeIdx + 1] = g
            cubeFloats[writeIdx + 2] = b
            cubeFloats[writeIdx + 3] = a
            writeIdx += 4
        }
        
        return Data(bytes: cubeFloats, count: cubeFloats.count * MemoryLayout<Float>.size)
    }
    
    // MARK: - 4. Phân tích file định dạng .cube
    private func parseCubeString(_ content: String) -> (Data, Int)? {
        let lines = content.components(separatedBy: .newlines)
        var dimension = 0
        var floats: [Float] = []
        
        for rawLine in lines {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty || line.hasPrefix("#") { continue }
            
            if line.uppercased().hasPrefix("LUT_3D_SIZE") {
                let parts = line.components(separatedBy: .whitespaces).filter { !$0.isEmpty }
                if parts.count >= 2, let size = Int(parts[1]) {
                    dimension = size
                    floats.reserveCapacity(dimension * dimension * dimension * 4)
                }
            } else if dimension > 0 {
                let parts = line.components(separatedBy: .whitespaces).filter { !$0.isEmpty }
                if parts.count >= 3,
                   let r = Float(parts[0]),
                   let g = Float(parts[1]),
                   let b = Float(parts[2]) {
                    floats.append(r)
                    floats.append(g)
                    floats.append(b)
                    floats.append(1.0)
                }
            }
        }
        
        guard dimension > 0, floats.count == dimension * dimension * dimension * 4 else { return nil }
        return (Data(bytes: floats, count: floats.count * MemoryLayout<Float>.size), dimension)
    }
    
    // MARK: - 5. Xử lý Trộn Màu theo Cường độ
    public func process(image inputImage: CIImage, with lutFilter: CIFilter?, intensity: Float) -> CIImage {
        guard let lutFilter = lutFilter, intensity > 0.001 else {
            return inputImage
        }
        
        lutFilter.setValue(inputImage, forKey: kCIInputImageKey)
        guard let filteredImage = lutFilter.outputImage else {
            return inputImage
        }
        
        if intensity >= 0.999 {
            return filteredImage
        }
        
        let maskColor = CIColor(red: 0, green: 0, blue: 0, alpha: CGFloat(intensity))
        let maskImage = CIImage(color: maskColor).cropped(to: inputImage.extent)
        
        guard let blendFilter = CIFilter(name: "CIBlendWithAlphaMask") else {
            return filteredImage
        }
        
        blendFilter.setValue(filteredImage, forKey: kCIInputImageKey)
        blendFilter.setValue(inputImage, forKey: kCIInputBackgroundImageKey)
        blendFilter.setValue(maskImage, forKey: kCIInputMaskImageKey)
        
        return blendFilter.outputImage ?? filteredImage
    }
}
