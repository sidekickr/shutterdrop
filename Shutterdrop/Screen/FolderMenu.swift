//
//  FolderMenu.swift
//  Shutterdrop
//

import SwiftUI

/// The name of the folder photos go to, and the menu to choose, add or forget one. The
/// privacy policy is at its end, because the App Store asks for it in the app and this is the
/// only menu.
struct FolderMenu: View {
  private static let privacyPolicy = URL(string: "https://sidekickr.com/shutterdrop/privacy.html")

  let state: CameraScreenState

  private var folders: FolderStore { state.folders }

  private var chosen: Binding<SaveFolder.ID?> {
    Binding { folders.chosen?.id } set: { id in
      folders.choose(folders.folders.first { $0.id == id })
    }
  }

  private var ownFolder: String {
    String(localized: "Shutterdrop’s own folder",
           comment: "The app's folder in Files, used when no other is chosen")
  }

  private var name: String {
    folders.chosen.map(folders.label(for:)) ?? ownFolder
  }

  var body: some View {
    Menu {
      Picker(selection: chosen) {
        ForEach(folders.folders) { folder in
          Label(folders.label(for: folder), systemImage: "folder").tag(folder.id as SaveFolder.ID?)
        }
        Label(ownFolder, systemImage: "camera").tag(nil as SaveFolder.ID?)
      } label: {
        Text("Save photos to", comment: "Heading of the list of folders")
      }
      .pickerStyle(.inline)

      Button { state.addFolder() } label: {
        Label {
          Text("Add a folder…", comment: "Opens the system's folder picker")
        } icon: {
          Image(systemName: "folder.badge.plus")
        }
      }
      if !folders.folders.isEmpty {
        Menu {
          ForEach(folders.folders) { folder in
            Button(folders.label(for: folder), role: .destructive) {
              Task { await state.forget(folder) }
            }
          }
        } label: {
          Label {
            Text("Forget a folder", comment: "A list of folders to take off the menu; nothing in them is deleted")
          } icon: {
            Image(systemName: "folder.badge.minus")
          }
        }
      }
      if let policy = Self.privacyPolicy {
        Divider()
        Link(destination: policy) {
          Label {
            Text("Privacy Policy", comment: "Opens the app's privacy policy in the browser")
          } icon: {
            Image(systemName: "hand.raised")
          }
        }
      }
    } label: {
      HStack(spacing: 8) {
        Image(systemName: "folder.fill")
        Text(name).lineLimit(1).truncationMode(.middle)
        Image(systemName: "chevron.up.chevron.down").imageScale(.small).opacity(0.6)
      }
      .font(.body.weight(.medium))
      .padding(.horizontal, 16)
      .padding(.vertical, 10)
      .background(.white.opacity(0.14), in: .capsule)
      .contentShape(.capsule)
    }
    .foregroundStyle(.white)
    .accessibilityLabel(Text("Saving photos to \(name)", comment: "The folder menu; a folder's name"))
  }
}
