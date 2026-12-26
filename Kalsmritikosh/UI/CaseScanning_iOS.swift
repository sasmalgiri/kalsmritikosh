//
//  CaseScanning_iOS.swift
//  Kalsmritikosh
//
//  One universal app (owner 2026-12-26): on iPhone and iPad a case scans paper straight in with the document camera.
//  The pages become one PDF, written whole before anything is added (a failed write adds nothing and says so), then the
//  PDF joins the case through the same add as "Add documents…" (intake receipt, on-device text recognition).
//

#if !os(macOS)
import SwiftUI
import UIKit
import VisionKit
import PDFKit
import os

/// VisionKit's document camera: the pages come back as images; a failure is reported, never a silent close.
struct CaseDocumentScanner: UIViewControllerRepresentable {
    let onScan: ([UIImage]) -> Void
    let onFailure: (Error) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onScan: onScan, onFailure: onFailure) }

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let vc = VNDocumentCameraViewController()
        vc.delegate = context.coordinator
        return vc
    }

    func updateUIViewController(_ vc: VNDocumentCameraViewController, context: Context) {}

    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        let onScan: ([UIImage]) -> Void
        let onFailure: (Error) -> Void
        init(onScan: @escaping ([UIImage]) -> Void, onFailure: @escaping (Error) -> Void) {
            self.onScan = onScan
            self.onFailure = onFailure
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            onScan((0..<scan.pageCount).map { scan.imageOfPage(at: $0) })
            controller.dismiss(animated: true)
        }
        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
            controller.dismiss(animated: true)
        }
        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) {
            onFailure(error)
            controller.dismiss(animated: true)
        }
    }
}

enum CaseScanPDF {
    /// The scanned pages as one PDF in a fresh temporary folder, every page or none: nil when a page cannot be placed or
    /// the file cannot be written whole.
    static func write(_ pages: [UIImage], now: Date = Date()) -> URL? {
        guard !pages.isEmpty else { return nil }
        let doc = PDFDocument()
        for (i, image) in pages.enumerated() {
            guard let page = PDFPage(image: image) else { return nil }
            doc.insert(page, at: i)
        }
        let stamp = ISO8601DateFormatter.string(from: now, timeZone: .current, formatOptions: [.withFullDate, .withTime])
            .replacingOccurrences(of: ":", with: "-")
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("CaseScans-\(UUID().uuidString)", isDirectory: true)
        do { try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true) } catch { return nil }
        let url = dir.appendingPathComponent("Scan \(stamp).pdf")
        guard let data = doc.dataRepresentation(), (try? data.write(to: url, options: .atomic)) != nil else { return nil }
        return url
    }
}

/// "Scan document": the camera, then the pages join the case as one PDF.
struct CaseScanButton: View {
    let addScan: (URL) -> Void
    let reportProblem: (String) -> Void
    @State private var scanning = false

    var body: some View {
        if VNDocumentCameraViewController.isSupported {
            Button { scanning = true } label: { Label("Scan document", systemImage: "doc.viewfinder") }
                .accessibilityIdentifier("case.scanDocument")
                .fullScreenCover(isPresented: $scanning) {
                    CaseDocumentScanner(onScan: { pages in
                        scanning = false
                        guard let url = CaseScanPDF.write(pages) else {
                            reportProblem("The scan could not be saved as a PDF, so nothing was added. Scan again.")
                            return
                        }
                        addScan(url)
                    }, onFailure: { error in
                        scanning = false
                        KalsmritikoshLog.app.error("Case scan failed: \(error.localizedDescription, privacy: .public)")
                        reportProblem("The camera stopped before the scan finished, so nothing was added: \(error.localizedDescription)")
                    })
                    .ignoresSafeArea()
                }
        }
    }
}
#endif
