//
//  FilmPreset.swift
//  FilmCameraLUT
//

import UIKit
import CoreImage

public struct FilmPreset {
    public let id: String
    public let name: String
    public let haldImageName: String?
    public let cubeFileName: String?
    
    public init(id: String, name: String, haldImageName: String? = nil, cubeFileName: String? = nil) {
        self.id = id
        self.name = name
        self.haldImageName = haldImageName
        self.cubeFileName = cubeFileName
    }
    
    public func loadFilter() -> CIFilter? {
        if let haldName = haldImageName, let image = UIImage(named: haldName) {
            return LUTProcessor.shared.makeFilter(fromHaldImage: image, dimension: 64)
        }
        if let cubeName = cubeFileName, let url = Bundle.main.url(forResource: cubeName, withExtension: "cube") {
            return LUTProcessor.shared.makeFilter(fromCubeFileAt: url)
        }
        return nil
    }
    
    public static let samplePresets: [FilmPreset] = [
        FilmPreset(id: "none", name: "Original"),
        FilmPreset(id: "portra400", name: "Portra 400", haldImageName: "hald_portra400"),
        FilmPreset(id: "cinestill800t", name: "CineStill 800T", haldImageName: "hald_cinestill"),
        FilmPreset(id: "fuji_superia", name: "Fuji Superia", haldImageName: "hald_superia"),
        FilmPreset(id: "tri_x_400", name: "B&W Tri-X", haldImageName: "hald_trix")
    ]
}
