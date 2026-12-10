import XCTest

extension XCTestCase {
  /// Saves PNG data as the screenshot of an entry point: the attachment `<entry point>.png`, kept after the run.
  /// The `Screenshots` job finds each entry point by this name.
  @MainActor
  func attachEntryPoint(_ entryPoint: String, png: Data) {
    let attachment = XCTAttachment(data: png, uniformTypeIdentifier: "public.png")
    attachment.name = "\(entryPoint).png"
    attachment.lifetime = .keepAlways
    add(attachment)
  }
}
