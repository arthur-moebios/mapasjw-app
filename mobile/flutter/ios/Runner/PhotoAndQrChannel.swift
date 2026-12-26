import AVFoundation
import Flutter
import PhotosUI
import UIKit

/// Canal `br.com.mapasjw.cartas/photo_qr`: escolher foto, tirar foto e ler QR.
/// As fotos voltam reduzidas (até 1600 px no lado maior) em JPEG.
final class PhotoAndQrChannel: NSObject, PHPickerViewControllerDelegate,
  UIImagePickerControllerDelegate, UINavigationControllerDelegate, UIAdaptivePresentationControllerDelegate
{
  static let channelName = "br.com.mapasjw.cartas/photo_qr"
  private static let maximumSide: CGFloat = 1600
  private static let jpegQuality: CGFloat = 0.85

  private var presenter: (() -> UIViewController?)?
  private var pendingResult: FlutterResult?

  func register(messenger: FlutterBinaryMessenger, presenter: @escaping () -> UIViewController?) {
    self.presenter = presenter
    let channel = FlutterMethodChannel(name: PhotoAndQrChannel.channelName, binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(FlutterError(code: "photo_unavailable", message: "Não foi possível abrir agora.", details: nil))
        return
      }
      switch call.method {
      case "pickPhoto":
        self.pickPhoto(result)
      case "takePhoto":
        self.takePhoto(result)
      case "scanQr":
        self.scanQr(result)
      case "openSettings":
        if let url = URL(string: UIApplication.openSettingsURLString) {
          UIApplication.shared.open(url, options: [:], completionHandler: nil)
        }
        result(true)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func begin(_ result: @escaping FlutterResult) -> Bool {
    if pendingResult != nil {
      result(FlutterError(code: "busy", message: "Já existe uma janela aberta.", details: nil))
      return false
    }
    pendingResult = result
    return true
  }

  private func finish(_ value: Any?) {
    guard let result = pendingResult else { return }
    pendingResult = nil
    result(value)
  }

  private func fail(_ code: String, _ message: String) {
    finish(FlutterError(code: code, message: message, details: nil))
  }

  // MARK: - Escolher foto

  private func pickPhoto(_ result: @escaping FlutterResult) {
    guard let top = presenter?() else {
      result(FlutterError(code: "photo_unavailable", message: "Não foi possível abrir as fotos.", details: nil))
      return
    }
    guard begin(result) else { return }
    var configuration = PHPickerConfiguration()
    configuration.filter = .images
    configuration.selectionLimit = 1
    let picker = PHPickerViewController(configuration: configuration)
    picker.delegate = self
    // Fechar arrastando para baixo não chama didFinishPicking: sem isto o canal ficaria preso.
    picker.presentationController?.delegate = self
    top.present(picker, animated: true)
  }

  func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
    finish(nil)
  }

  func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
    picker.dismiss(animated: true)
    guard let provider = results.first?.itemProvider else {
      finish(nil)
      return
    }
    guard provider.canLoadObject(ofClass: UIImage.self) else {
      fail("photo_read_failed", "Não foi possível ler a foto escolhida.")
      return
    }
    provider.loadObject(ofClass: UIImage.self) { [weak self] object, _ in
      guard let image = object as? UIImage else {
        DispatchQueue.main.async { self?.fail("photo_read_failed", "Não foi possível ler a foto escolhida.") }
        return
      }
      let payload = PhotoAndQrChannel.reduced(image)
      DispatchQueue.main.async { self?.finishWithPhoto(payload, name: "foto.jpg") }
    }
  }

  private func finishWithPhoto(_ data: Data?, name: String) {
    guard let data, !data.isEmpty else {
      fail("photo_read_failed", "Não foi possível ler a foto.")
      return
    }
    finish(["fileName": name, "bytes": FlutterStandardTypedData(bytes: data)])
  }

  // MARK: - Tirar foto

  private func takePhoto(_ result: @escaping FlutterResult) {
    guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
      result(FlutterError(code: "camera_unavailable", message: "Este aparelho não tem câmera disponível.", details: nil))
      return
    }
    guard presenter?() != nil else {
      result(FlutterError(code: "photo_unavailable", message: "Não foi possível abrir a câmera.", details: nil))
      return
    }
    guard begin(result) else { return }
    PhotoAndQrChannel.withCameraAccess { [weak self] granted in
      guard let self else { return }
      guard granted else {
        self.fail("camera_denied", "O Mapas JW não pode usar a câmera. Libere o acesso nos Ajustes do aparelho.")
        return
      }
      guard let top = self.presenter?() else {
        self.fail("photo_unavailable", "Não foi possível abrir a câmera.")
        return
      }
      let picker = UIImagePickerController()
      picker.sourceType = .camera
      picker.cameraCaptureMode = .photo
      picker.delegate = self
      picker.presentationController?.delegate = self
      top.present(picker, animated: true)
    }
  }

  func imagePickerController(
    _ picker: UIImagePickerController,
    didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
  ) {
    picker.dismiss(animated: true)
    guard let image = info[.originalImage] as? UIImage else {
      fail("photo_read_failed", "Não foi possível ler a foto.")
      return
    }
    DispatchQueue.global(qos: .userInitiated).async { [weak self] in
      let payload = PhotoAndQrChannel.reduced(image)
      DispatchQueue.main.async { self?.finishWithPhoto(payload, name: "foto.jpg") }
    }
  }

  func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
    picker.dismiss(animated: true)
    finish(nil)
  }

  // MARK: - Ler QR

  private func scanQr(_ result: @escaping FlutterResult) {
    guard presenter?() != nil else {
      result(FlutterError(code: "photo_unavailable", message: "Não foi possível abrir a câmera.", details: nil))
      return
    }
    guard AVCaptureDevice.default(for: .video) != nil else {
      result(FlutterError(code: "camera_unavailable", message: "Este aparelho não tem câmera disponível.", details: nil))
      return
    }
    guard begin(result) else { return }
    PhotoAndQrChannel.withCameraAccess { [weak self] granted in
      guard let self else { return }
      guard granted else {
        self.fail("camera_denied", "O Mapas JW não pode usar a câmera. Libere o acesso nos Ajustes do aparelho.")
        return
      }
      guard let top = self.presenter?() else {
        self.fail("photo_unavailable", "Não foi possível abrir a câmera.")
        return
      }
      let scanner = QrScannerViewController()
      scanner.modalPresentationStyle = .fullScreen
      scanner.onFinish = { [weak self] text in
        self?.finish(text)
      }
      top.present(scanner, animated: true)
    }
  }

  // MARK: - Apoio

  private static func withCameraAccess(_ done: @escaping (Bool) -> Void) {
    switch AVCaptureDevice.authorizationStatus(for: .video) {
    case .authorized:
      done(true)
    case .notDetermined:
      AVCaptureDevice.requestAccess(for: .video) { granted in
        DispatchQueue.main.async { done(granted) }
      }
    default:
      done(false)
    }
  }

  /// Redesenha na orientação certa, com no máximo 1600 px no lado maior, em JPEG.
  private static func reduced(_ image: UIImage) -> Data? {
    let size = image.size
    guard size.width > 0, size.height > 0 else { return nil }
    let longest = max(size.width, size.height)
    let ratio = longest > maximumSide ? maximumSide / longest : 1
    let target = CGSize(width: (size.width * ratio).rounded(), height: (size.height * ratio).rounded())
    let format = UIGraphicsImageRendererFormat.default()
    format.scale = 1
    format.opaque = true
    let renderer = UIGraphicsImageRenderer(size: target, format: format)
    let redrawn = renderer.image { _ in
      image.draw(in: CGRect(origin: .zero, size: target))
    }
    return redrawn.jpegData(compressionQuality: jpegQuality)
  }
}

/// Visor simples de QR: câmera, moldura, fechar e lanterna.
final class QrScannerViewController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
  var onFinish: ((String?) -> Void)?

  private let session = AVCaptureSession()
  private var previewLayer: AVCaptureVideoPreviewLayer?
  private var device: AVCaptureDevice?
  private var finished = false
  private var delivered = false
  private let torchButton = UIButton(type: .system)

  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = .black
    configureSession()
    configureOverlay()
  }

  override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)
    DispatchQueue.global(qos: .userInitiated).async { [session] in
      if !session.isRunning { session.startRunning() }
    }
  }

  override func viewWillDisappear(_ animated: Bool) {
    super.viewWillDisappear(animated)
    setTorch(false)
    DispatchQueue.global(qos: .userInitiated).async { [session] in
      if session.isRunning { session.stopRunning() }
    }
  }

  override func viewDidDisappear(_ animated: Bool) {
    super.viewDidDisappear(animated)
    // Fechado por outro caminho (sistema, outra janela): o canal sempre recebe uma resposta.
    if !finished && (isBeingDismissed || presentingViewController == nil) {
      finished = true
      deliver(nil)
    }
  }

  deinit {
    deliver(nil)
  }

  private func deliver(_ text: String?) {
    if delivered { return }
    delivered = true
    onFinish?(text)
  }

  override func viewDidLayoutSubviews() {
    super.viewDidLayoutSubviews()
    previewLayer?.frame = view.bounds
  }

  override var prefersStatusBarHidden: Bool { true }

  private func configureSession() {
    guard let camera = AVCaptureDevice.default(for: .video),
          let input = try? AVCaptureDeviceInput(device: camera),
          session.canAddInput(input)
    else {
      DispatchQueue.main.async { [weak self] in self?.close(nil) }
      return
    }
    device = camera
    session.addInput(input)
    let output = AVCaptureMetadataOutput()
    guard session.canAddOutput(output) else {
      DispatchQueue.main.async { [weak self] in self?.close(nil) }
      return
    }
    session.addOutput(output)
    output.setMetadataObjectsDelegate(self, queue: DispatchQueue.main)
    output.metadataObjectTypes = [.qr]
    let layer = AVCaptureVideoPreviewLayer(session: session)
    layer.videoGravity = .resizeAspectFill
    layer.frame = view.bounds
    view.layer.addSublayer(layer)
    previewLayer = layer
  }

  private func configureOverlay() {
    let frame = UIView()
    frame.translatesAutoresizingMaskIntoConstraints = false
    frame.layer.borderColor = UIColor.white.cgColor
    frame.layer.borderWidth = 3
    frame.layer.cornerRadius = 24
    frame.isUserInteractionEnabled = false
    view.addSubview(frame)

    let hint = UILabel()
    hint.translatesAutoresizingMaskIntoConstraints = false
    hint.text = "Aponte para o QR do cartão"
    hint.textColor = .white
    hint.font = UIFont.systemFont(ofSize: 16, weight: .semibold)
    hint.textAlignment = .center
    view.addSubview(hint)

    let close = UIButton(type: .system)
    close.translatesAutoresizingMaskIntoConstraints = false
    close.setTitle("Fechar", for: .normal)
    close.setTitleColor(.white, for: .normal)
    close.titleLabel?.font = UIFont.systemFont(ofSize: 17, weight: .semibold)
    close.backgroundColor = UIColor(white: 0, alpha: 0.5)
    close.layer.cornerRadius = 22
    close.contentEdgeInsets = UIEdgeInsets(top: 0, left: 20, bottom: 0, right: 20)
    close.addTarget(self, action: #selector(closeTapped), for: .touchUpInside)
    view.addSubview(close)

    torchButton.translatesAutoresizingMaskIntoConstraints = false
    torchButton.setTitle("Lanterna", for: .normal)
    torchButton.setTitleColor(.white, for: .normal)
    torchButton.titleLabel?.font = UIFont.systemFont(ofSize: 17, weight: .semibold)
    torchButton.backgroundColor = UIColor(white: 0, alpha: 0.5)
    torchButton.layer.cornerRadius = 22
    torchButton.contentEdgeInsets = UIEdgeInsets(top: 0, left: 20, bottom: 0, right: 20)
    torchButton.addTarget(self, action: #selector(torchTapped), for: .touchUpInside)
    torchButton.isHidden = !(device?.hasTorch ?? false)
    view.addSubview(torchButton)

    NSLayoutConstraint.activate([
      frame.centerXAnchor.constraint(equalTo: view.centerXAnchor),
      frame.centerYAnchor.constraint(equalTo: view.centerYAnchor),
      frame.widthAnchor.constraint(equalTo: view.widthAnchor, multiplier: 0.7),
      frame.heightAnchor.constraint(equalTo: frame.widthAnchor),
      hint.topAnchor.constraint(equalTo: frame.bottomAnchor, constant: 20),
      hint.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
      hint.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
      close.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
      close.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -24),
      close.heightAnchor.constraint(equalToConstant: 44),
      torchButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
      torchButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -24),
      torchButton.heightAnchor.constraint(equalToConstant: 44),
    ])
  }

  @objc private func closeTapped() {
    close(nil)
  }

  @objc private func torchTapped() {
    guard let device, device.hasTorch else { return }
    setTorch(device.torchMode != .on)
  }

  private func setTorch(_ on: Bool) {
    guard let device, device.hasTorch else { return }
    do {
      try device.lockForConfiguration()
      device.torchMode = on ? .on : .off
      device.unlockForConfiguration()
    } catch {
      // Sem lanterna agora: o visor continua funcionando.
    }
  }

  func metadataOutput(
    _ output: AVCaptureMetadataOutput,
    didOutput metadataObjects: [AVMetadataObject],
    from connection: AVCaptureConnection
  ) {
    guard !finished,
          let code = metadataObjects.compactMap({ $0 as? AVMetadataMachineReadableCodeObject }).first,
          let text = code.stringValue, !text.isEmpty
    else { return }
    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    close(text)
  }

  private func close(_ text: String?) {
    if finished { return }
    finished = true
    dismiss(animated: true) { [weak self] in
      self?.deliver(text)
    }
  }
}
