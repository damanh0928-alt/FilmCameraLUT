//
//  MetalPreviewView.swift
//  FilmCameraLUT
//

import UIKit
import MetalKit
import CoreImage

public final class MetalPreviewView: MTKView {
    
    private var commandQueue: MTLCommandQueue?
    private var ciContext: CIContext?
    
    private var currentCIImage: CIImage?
    private let renderLock = NSLock()
    
    public override init(frame frameRect: CGRect, device: MTLDevice?) {
        let metalDevice = device ?? MTLCreateSystemDefaultDevice()
        super.init(frame: frameRect, device: metalDevice)
        commonInit()
    }
    
    public required init(coder: NSCoder) {
        super.init(coder: coder)
        self.device = MTLCreateSystemDefaultDevice()
        commonInit()
    }
    
    private func commonInit() {
        guard let metalDevice = self.device else {
            return
        }
        
        self.commandQueue = metalDevice.makeCommandQueue()
        if let queue = self.commandQueue {
            self.ciContext = CIContext(mtlCommandQueue: queue, options: [
                .workingColorSpace: NSNull(),
                .cacheIntermediates: false
            ])
        }
        
        self.framebufferOnly = false
        self.enableSetNeedsDisplay = false
        self.isPaused = true
        self.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1.0)
        self.contentMode = .scaleAspectFill
    }
    
    public func render(ciImage: CIImage) {
        renderLock.lock()
        self.currentCIImage = ciImage
        renderLock.unlock()
        
        self.draw()
    }
    
    public override func draw(_ rect: CGRect) {
        guard let currentDrawable = self.currentDrawable,
              let commandQueue = self.commandQueue,
              let ciContext = self.ciContext else { return }
        
        renderLock.lock()
        guard let image = self.currentCIImage else {
            renderLock.unlock()
            return
        }
        renderLock.unlock()
        
        guard let commandBuffer = commandQueue.makeCommandBuffer() else { return }
        
        let drawableSize = self.drawableSize
        guard drawableSize.width > 0 && drawableSize.height > 0 else { return }
        
        let targetRect = CGRect(origin: .zero, size: drawableSize)
        let imageSize = image.extent.size
        guard imageSize.width > 0 && imageSize.height > 0 else { return }
        
        let scaleX = drawableSize.width / imageSize.width
        let scaleY = drawableSize.height / imageSize.height
        let scale = max(scaleX, scaleY)
        
        let scaledImage = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let originX = (scaledImage.extent.width - drawableSize.width) / 2.0
        let originY = (scaledImage.extent.height - drawableSize.height) / 2.0
        let centeredImage = scaledImage.transformed(by: CGAffineTransform(translationX: -originX, y: -originY))
        
        let destination = CIRenderDestination(
            width: Int(drawableSize.width),
            height: Int(drawableSize.height),
            pixelFormat: self.colorPixelFormat,
            commandBuffer: commandBuffer,
            mtlTextureProvider: { () -> MTLTexture in
                return currentDrawable.texture
            }
        )
        
        do {
            try ciContext.startTask(toRender: centeredImage, from: targetRect, to: destination, at: .zero)
            commandBuffer.present(currentDrawable)
            commandBuffer.commit()
        } catch {
            print("[MetalPreviewView] Render error: \(error.localizedDescription)")
        }
    }
}
