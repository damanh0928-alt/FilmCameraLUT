//
//  CameraViewController.swift
//  FilmCameraLUT
//

import UIKit
import CoreImage
import AVFoundation
import Photos

public final class CameraViewController: UIViewController {
    
    // MARK: - Core Services
    private let cameraService = CameraService()
    private var metalPreview: MetalPreviewView!
    private let ciContext = CIContext(options: [.useSoftwareRenderer: false])
    
    // MARK: - State
    private var presets: [FilmPreset] = FilmPreset.samplePresets
    private var currentPreset: FilmPreset = FilmPreset.samplePresets[0]
    private var currentFilter: CIFilter? = nil
    private var currentIntensity: Float = 1.0
    
    // MARK: - UI Components
    private let bottomControlsView = UIView()
    private let intensitySlider = UISlider()
    private let intensityLabel = UILabel()
    private let shutterButton = UIButton(type: .custom)
    private let focusIndicator = UIView()
    private var presetCollectionView: UICollectionView!
    
    private let feedbackGenerator = UIImpactFeedbackGenerator(style: .medium)
    
    // MARK: - Lifecycle
    public override func viewDidLoad() {
        super.viewDidLoad()
        setupMetalPreview()
        setupUI()
        setupPresetCollectionView()
        setupCamera()
        
        feedbackGenerator.prepare()
    }
    
    public override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        cameraService.startSession()
    }
    
    public override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        cameraService.stopSession()
    }
    
    public override var prefersStatusBarHidden: Bool { return true }
    
    // MARK: - 1. Setup Metal View
    private func setupMetalPreview() {
        metalPreview = MetalPreviewView(frame: view.bounds)
        metalPreview.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(metalPreview)
        
        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(handleTapToFocus(_:)))
        metalPreview.addGestureRecognizer(tapGesture)
    }
    
    // MARK: - 2. Setup Camera
    private func setupCamera() {
        cameraService.delegate = self
        cameraService.checkPermissions { [weak self] granted in
            guard let self = self else { return }
            if granted {
                self.cameraService.setupSession { success in
                    if success {
                        self.cameraService.startSession()
                    } else {
                        self.showAlert(title: "Lỗi Camera", message: "Không thể khởi tạo camera.")
                    }
                }
            } else {
                self.showAlert(title: "Cần cấp quyền", message: "Vui lòng cho phép ứng dụng truy cập Camera & Photos trong Cài đặt.")
            }
        }
    }
    
    // MARK: - 3. Setup UI Overlay
    private func setupUI() {
        bottomControlsView.backgroundColor = UIColor.black.withAlphaComponent(0.4)
        bottomControlsView.layer.cornerRadius = 24
        bottomControlsView.clipsToBounds = true
        bottomControlsView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(bottomControlsView)
        
        intensitySlider.minimumValue = 0.0
        intensitySlider.maximumValue = 1.0
        intensitySlider.value = 1.0
        intensitySlider.minimumTrackTintColor = .systemYellow
        intensitySlider.maximumTrackTintColor = UIColor.white.withAlphaComponent(0.3)
        intensitySlider.addTarget(self, action: #selector(sliderValueChanged(_:)), for: .valueChanged)
        intensitySlider.translatesAutoresizingMaskIntoConstraints = false
        bottomControlsView.addSubview(intensitySlider)
        
        intensityLabel.text = "100%"
        intensityLabel.textColor = .white
        intensityLabel.font = .monospacedDigitSystemFont(ofSize: 13, weight: .bold)
        intensityLabel.textAlignment = .right
        intensityLabel.translatesAutoresizingMaskIntoConstraints = false
        bottomControlsView.addSubview(intensityLabel)
        
        let outerSize: CGFloat = 78
        shutterButton.layer.cornerRadius = outerSize / 2
        shutterButton.layer.borderWidth = 4
        shutterButton.layer.borderColor = UIColor.white.cgColor
        shutterButton.backgroundColor = .clear
        shutterButton.translatesAutoresizingMaskIntoConstraints = false
        shutterButton.addTarget(self, action: #selector(shutterButtonTapped), for: .touchUpInside)
        
        let innerCircle = UIView()
        innerCircle.backgroundColor = .white
        innerCircle.layer.cornerRadius = (outerSize - 16) / 2
        innerCircle.isUserInteractionEnabled = false
        innerCircle.translatesAutoresizingMaskIntoConstraints = false
        shutterButton.addSubview(innerCircle)
        bottomControlsView.addSubview(shutterButton)
        
        focusIndicator.frame = CGRect(x: 0, y: 0, width: 70, height: 70)
        focusIndicator.layer.borderColor = UIColor.systemYellow.cgColor
        focusIndicator.layer.borderWidth = 1.5
        focusIndicator.backgroundColor = .clear
        focusIndicator.alpha = 0.0
        view.addSubview(focusIndicator)
        
        NSLayoutConstraint.activate([
            bottomControlsView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            bottomControlsView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
            bottomControlsView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -10),
            bottomControlsView.heightAnchor.constraint(equalToConstant: 220),
            
            intensitySlider.leadingAnchor.constraint(equalTo: bottomControlsView.leadingAnchor, constant: 20),
            intensitySlider.trailingAnchor.constraint(equalTo: intensityLabel.leadingAnchor, constant: -10),
            intensitySlider.topAnchor.constraint(equalTo: bottomControlsView.topAnchor, constant: 12),
            
            intensityLabel.trailingAnchor.constraint(equalTo: bottomControlsView.trailingAnchor, constant: -20),
            intensityLabel.centerYAnchor.constraint(equalTo: intensitySlider.centerYAnchor),
            intensityLabel.widthAnchor.constraint(equalToConstant: 48),
            
            shutterButton.widthAnchor.constraint(equalToConstant: outerSize),
            shutterButton.heightAnchor.constraint(equalToConstant: outerSize),
            shutterButton.centerXAnchor.constraint(equalTo: bottomControlsView.centerXAnchor),
            shutterButton.bottomAnchor.constraint(equalTo: bottomControlsView.bottomAnchor, constant: -16),
            
            innerCircle.centerXAnchor.constraint(equalTo: shutterButton.centerXAnchor),
            innerCircle.centerYAnchor.constraint(equalTo: shutterButton.centerYAnchor),
            innerCircle.widthAnchor.constraint(equalToConstant: outerSize - 16),
            innerCircle.heightAnchor.constraint(equalToConstant: outerSize - 16)
        ])
    }
    
    // MARK: - 4. Preset Horizontal CollectionView
    private func setupPresetCollectionView() {
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .horizontal
        layout.itemSize = CGSize(width: 95, height: 34)
        layout.minimumInteritemSpacing = 8
        layout.sectionInset = UIEdgeInsets(top: 0, left: 16, bottom: 0, right: 16)
        
        presetCollectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        presetCollectionView.backgroundColor = .clear
        presetCollectionView.showsHorizontalScrollIndicator = false
        presetCollectionView.delegate = self
        presetCollectionView.dataSource = self
        presetCollectionView.register(PresetCell.self, forCellWithReuseIdentifier: PresetCell.reuseId)
        presetCollectionView.translatesAutoresizingMaskIntoConstraints = false
        
        bottomControlsView.addSubview(presetCollectionView)
        
        NSLayoutConstraint.activate([
            presetCollectionView.leadingAnchor.constraint(equalTo: bottomControlsView.leadingAnchor),
            presetCollectionView.trailingAnchor.constraint(equalTo: bottomControlsView.trailingAnchor),
            presetCollectionView.topAnchor.constraint(equalTo: intensitySlider.bottomAnchor, constant: 10),
            presetCollectionView.heightAnchor.constraint(equalToConstant: 40)
        ])
        
        presetCollectionView.selectItem(at: IndexPath(item: 0, section: 0), animated: false, scrollPosition: .left)
    }
    
    // MARK: - Actions
    @objc private func sliderValueChanged(_ sender: UISlider) {
        self.currentIntensity = sender.value
        let percent = Int(sender.value * 100)
        self.intensityLabel.text = "\(percent)%"
    }
    
    @objc private func handleTapToFocus(_ gesture: UITapGestureRecognizer) {
        let location = gesture.location(in: metalPreview)
        let focusPoint = CGPoint(
            x: location.y / metalPreview.bounds.height,
            y: 1.0 - (location.x / metalPreview.bounds.width)
        )
        
        cameraService.focus(at: focusPoint)
        
        focusIndicator.center = location
        focusIndicator.transform = CGAffineTransform(scaleX: 1.4, y: 1.4)
        focusIndicator.alpha = 1.0
        
        UIView.animate(withDuration: 0.3, animations: {
            self.focusIndicator.transform = .identity
        }) { _ in
            UIView.animate(withDuration: 0.5, delay: 1.0, options: [], animations: {
                self.focusIndicator.alpha = 0.0
            }, completion: nil)
        }
    }
    
    @objc private func shutterButtonTapped() {
        feedbackGenerator.impactOccurred()
        
        let flashView = UIView(frame: view.bounds)
        flashView.backgroundColor = .white
        view.addSubview(flashView)
        UIView.animate(withDuration: 0.25, animations: {
            flashView.alpha = 0.0
        }) { _ in
            flashView.removeFromSuperview()
        }
        
        cameraService.captureHighResolutionPhoto()
    }
    
    private func showAlert(title: String, message: String) {
        DispatchQueue.main.async {
            let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .default))
            self.present(alert, animated: true)
        }
    }
    
    private func showToast(message: String) {
        DispatchQueue.main.async {
            let toast = UILabel()
            toast.text = message
            toast.textColor = .black
            toast.backgroundColor = UIColor.white.withAlphaComponent(0.9)
            toast.textAlignment = .center
            toast.font = .systemFont(ofSize: 14, weight: .semibold)
            toast.layer.cornerRadius = 18
            toast.clipsToBounds = true
            toast.alpha = 0.0
            toast.translatesAutoresizingMaskIntoConstraints = false
            self.view.addSubview(toast)
            
            NSLayoutConstraint.activate([
                toast.centerXAnchor.constraint(equalTo: self.view.centerXAnchor),
                toast.topAnchor.constraint(equalTo: self.view.safeAreaLayoutGuide.topAnchor, constant: 20),
                toast.heightAnchor.constraint(equalToConstant: 36),
                toast.widthAnchor.constraint(greaterThanOrEqualToConstant: 160)
            ])
            
            UIView.animate(withDuration: 0.3, animations: {
                toast.alpha = 1.0
            }) { _ in
                UIView.animate(withDuration: 0.3, delay: 1.5, options: [], animations: {
                    toast.alpha = 0.0
                }) { _ in
                    toast.removeFromSuperview()
                }
            }
        }
    }
}

// MARK: - CameraServiceDelegate
extension CameraViewController: CameraServiceDelegate {
    
    public func cameraService(_ service: CameraService, didOutputSampleBuffer sampleBuffer: CMSampleBuffer) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        
        let rawCIImage = CIImage(cvPixelBuffer: pixelBuffer)
        let finalImage = LUTProcessor.shared.process(
            image: rawCIImage,
            with: self.currentFilter,
            intensity: self.currentIntensity
        )
        
        self.metalPreview.render(ciImage: finalImage)
    }
    
    public func cameraService(_ service: CameraService, didCaptureHighResPhoto photo: UIImage?, error: Error?) {
        guard let photo = photo, let cgImage = photo.cgImage else {
            showAlert(title: "Lỗi", message: "Không thể chụp ảnh: \(error?.localizedDescription ?? "Unknown")")
            return
        }
        
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            
            let rawCIImage = CIImage(cgImage: cgImage)
            let processedCIImage = LUTProcessor.shared.process(
                image: rawCIImage,
                with: self.currentFilter,
                intensity: self.currentIntensity
            )
            
            guard let finalCGImage = self.ciContext.createCGImage(processedCIImage, from: processedCIImage.extent) else {
                return
            }
            
            let finalImage = UIImage(cgImage: finalCGImage, scale: photo.scale, orientation: photo.imageOrientation)
            
            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest.creationRequestForAsset(from: finalImage)
            }) { success, error in
                if success {
                    self.showToast(message: "📸 Đã lưu vào Ảnh!")
                } else {
                    self.showAlert(title: "Lỗi lưu ảnh", message: error?.localizedDescription ?? "")
                }
            }
        }
    }
}

// MARK: - UICollectionView DataSource & Delegate
extension CameraViewController: UICollectionViewDataSource, UICollectionViewDelegate {
    
    public func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        return presets.count
    }
    
    public func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: PresetCell.reuseId, for: indexPath) as! PresetCell
        let preset = presets[indexPath.item]
        cell.configure(name: preset.name, isSelected: preset.id == currentPreset.id)
        return cell
    }
    
    public func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        feedbackGenerator.impactOccurred()
        self.currentPreset = presets[indexPath.item]
        self.currentFilter = self.currentPreset.loadFilter()
        collectionView.reloadData()
    }
}

// MARK: - PresetCell
public final class PresetCell: UICollectionViewCell {
    public static let reuseId = "PresetCell"
    private let titleLabel = UILabel()
    
    public override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.layer.cornerRadius = 17
        contentView.clipsToBounds = true
        
        titleLabel.font = .systemFont(ofSize: 12, weight: .bold)
        titleLabel.textAlignment = .center
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(titleLabel)
        
        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: contentView.topAnchor),
            titleLabel.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            titleLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 6),
            titleLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -6)
        ])
    }
    
    public required init?(coder: NSCoder) { fatalError() }
    
    public func configure(name: String, isSelected: Bool) {
        titleLabel.text = name
        if isSelected {
            contentView.backgroundColor = .systemYellow
            titleLabel.textColor = .black
        } else {
            contentView.backgroundColor = UIColor.white.withAlphaComponent(0.2)
            titleLabel.textColor = .white
        }
    }
}
