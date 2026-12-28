//
//  CameraScreen.swift
//  Shutterdrop
//

import AVKit
import SwiftUI
import UniformTypeIdentifiers

/// The app's one screen: the preview, and the controls below it in a tall window or beside
/// it in a wide one.
struct CameraScreen: View {
  /// The width of the controls beside the preview.
  nonisolated static let sideWidth: CGFloat = 320

  @Bindable var state: CameraScreenState

  @Environment(\.scenePhase) private var scenePhase
  @State private var isWide = false

  var body: some View {
    Group {
      if case .denied(let canOpenSettings) = state.camera {
        CameraDeniedScreen(canOpenSettings: canOpenSettings)
      } else {
        camera
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(.black)
    .preferredColorScheme(.dark)
    .onChange(of: scenePhase, initial: true) { _, phase in
      switch phase {
      case .active: Task { await state.activate() }
      case .background: state.deactivate()
      default: break
      }
    }
    .fileImporter(isPresented: $state.isPickingFolder, allowedContentTypes: [.folder]) { result in
      Task { await state.folderPicked(result) }
    }
  }

  /// One copy of the preview and the controls, moved between two layouts, so turning an
  /// iPad does not make the preview again.
  private var camera: some View {
    let layout = isWide
      ? AnyLayout(HStackLayout(spacing: 0))
      : AnyLayout(VStackLayout(spacing: 0))
    return layout {
      preview
      controls
        .frame(width: isWide ? Self.sideWidth : nil)
        .frame(maxHeight: isWide ? .infinity : nil)
    }
    .onGeometryChange(for: Bool.self) { Self.isWide($0.size) } action: { isWide = $0 }
    .onCameraCaptureEvent(isEnabled: state.hearsCaptureButtons) { event in
      if event.phase == .ended { state.takePhoto() }
    }
  }

  nonisolated static func isWide(_ size: CGSize) -> Bool {
    size.width > size.height
  }

  private var preview: some View {
    ZStack {
      if let view = state.preview {
        CameraPreview(view: view)
          .opacity(state.isShutterClosed ? 0 : 1)
          .accessibilityLabel(Text("Camera preview", comment: "The live picture"))
      }
      CameraMessage(status: state.camera) {
        Task { await state.restartCamera() }
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }

  private var controls: some View {
    VStack(spacing: 16) {
      FolderMenu(state: state)
      NoticeLine(notice: state.notice) { remedy in
        switch remedy {
        case .tryAgain: Task { await state.retry() }
        case .chooseFolder: state.pickFolderAgain()
        }
      }
      .frame(minHeight: 36, alignment: .top)
      if isWide { Spacer(minLength: 0) }
      ShutterButton(isTakingPhoto: state.isTakingPhoto) { state.takePhoto() }
        .disabled(!state.canTakePhoto)
        .frame(maxWidth: .infinity)
        .overlay(alignment: .leading) {
          if state.measuresDistance {
            DistanceReadout(distance: state.distance).frame(width: 96, alignment: .leading)
          }
        }
        .overlay(alignment: .trailing) { torch }
      if isWide { Spacer(minLength: 0) }
    }
    .padding(16)
  }

  @ViewBuilder private var torch: some View {
    if state.hasTorch {
      Button { state.toggleTorch() } label: {
        Image(systemName: state.isTorchOn ? "flashlight.on.fill" : "flashlight.off.fill")
          .font(.system(size: 22))
          .frame(width: 52, height: 52)
          .background(.white.opacity(state.isTorchOn ? 0.9 : 0.14), in: .circle)
          .foregroundStyle(state.isTorchOn ? .black : .white)
          .contentShape(.circle)
      }
      .buttonStyle(.plain)
      .disabled(state.camera != .running)
      .accessibilityLabel(Text("Torch", comment: "A button that turns the torch on and off"))
      .accessibilityAddTraits(state.isTorchOn ? .isSelected : [])
    }
  }
}
