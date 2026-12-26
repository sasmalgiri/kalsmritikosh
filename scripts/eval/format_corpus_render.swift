//
//  format_corpus_render.swift — DEV-TIME ONLY helper of scripts/eval/format_corpus.py (owner 2026-12-21 format-coverage
//  pass). Draws text with Core Text (correct shaping for Devanagari, Arabic right-to-left joining, CJK) into:
//    png   — a page picture (optionally a handwriting font, low contrast, rotation, slight skew)
//    pdf   — a born-digital PDF (real text objects), optionally with a user/owner password
//    pdfimg — an image-only PDF (each page a picture: a scan)
//    pdfmix — page 1 born-digital, page 2 a picture
//    video — a short movie (frames showing text) with an optional sound track, written as .mov or .mp4
//  The app never runs this; it produces the synthetic corpus under KalsmritikoshTests/Fixtures/FormatCorpus.
//  Run: CLANG_MODULE_CACHE_PATH=/tmp/swiftmc xcrun swift -module-cache-path /tmp/swiftmc format_corpus_render.swift jobs.json
//

import AppKit
import AVFoundation
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

struct Job: Decodable {
    let kind: String
    let out: String
    var pages: [[String]]? = nil
    var lines: [String]? = nil
    var font: String? = nil
    var size: Double? = nil
    var rtl: Bool? = nil
    var rotate: Double? = nil
    var contrast: Double? = nil      // 1 = black on white; 0.25 = grey on light grey
    var width: Int? = nil
    var height: Int? = nil
    var password: String? = nil
    var images: [String]? = nil
    var audio: String? = nil
    var seconds: Double? = nil
    var jpegQuality: Double? = nil
}

func attributed(_ lines: [String], font: String?, size: Double, rtl: Bool, gray: CGFloat) -> NSAttributedString {
    let f: NSFont = font.flatMap { NSFont(name: $0, size: size) } ?? NSFont.systemFont(ofSize: size)
    let para = NSMutableParagraphStyle()
    para.lineSpacing = size * 0.35
    para.paragraphSpacing = size * 0.5
    if rtl { para.baseWritingDirection = .rightToLeft; para.alignment = .right }
    let color = NSColor(calibratedWhite: gray, alpha: 1)
    return NSAttributedString(string: lines.joined(separator: "\n"),
                              attributes: [.font: f, .paragraphStyle: para, .foregroundColor: color])
}

func drawText(_ ctx: CGContext, _ text: NSAttributedString, in rect: CGRect) {
    let setter = CTFramesetterCreateWithAttributedString(text)
    let path = CGPath(rect: rect, transform: nil)
    let frame = CTFramesetterCreateFrame(setter, CFRange(location: 0, length: 0), path, nil)
    CTFrameDraw(frame, ctx)
}

func pageImage(_ job: Job, lines: [String]) -> CGImage {
    let w = job.width ?? 1240, h = job.height ?? 1754
    let contrast = job.contrast ?? 1
    let paper: CGFloat = contrast >= 1 ? 1 : 0.86
    let ink: CGFloat = contrast >= 1 ? 0.05 : CGFloat(0.86 - 0.86 * contrast)
    let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setFillColor(CGColor(gray: paper, alpha: 1))
    ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
    let ns = NSGraphicsContext(cgContext: ctx, flipped: false)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = ns
    if let r = job.rotate, r != 0 {
        ctx.translateBy(x: CGFloat(w) / 2, y: CGFloat(h) / 2)
        ctx.rotate(by: CGFloat(r) * .pi / 180)
        ctx.translateBy(x: -CGFloat(w) / 2, y: -CGFloat(h) / 2)
    }
    let text = attributed(lines, font: job.font, size: job.size ?? 34, rtl: job.rtl ?? false, gray: ink)
    drawText(ctx, text, in: CGRect(x: 90, y: 90, width: CGFloat(w) - 180, height: CGFloat(h) - 180))
    NSGraphicsContext.restoreGraphicsState()
    return ctx.makeImage()!
}

func writePNG(_ image: CGImage, _ path: String) {
    let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, image, nil)
    CGImageDestinationFinalize(dest)
}

func jpegData(_ image: CGImage, quality: Double) -> Data {
    let data = NSMutableData()
    let dest = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
    CGImageDestinationFinalize(dest)
    return data as Data
}

func pdfContext(_ path: String, password: String?) -> (CGContext, CGRect) {
    var box = CGRect(x: 0, y: 0, width: 595, height: 842)
    var info: [CFString: Any] = [kCGPDFContextCreator: "format_corpus (synthetic)", kCGPDFContextTitle: "Synthetic test document"]
    if let password {
        info[kCGPDFContextUserPassword] = password
        info[kCGPDFContextOwnerPassword] = password + "-owner"
    }
    let ctx = CGContext(URL(fileURLWithPath: path) as CFURL, mediaBox: &box, info as CFDictionary)!
    return (ctx, box)
}

func nativePage(_ ctx: CGContext, _ box: CGRect, _ job: Job, _ lines: [String]) {
    ctx.beginPDFPage(nil)
    let ns = NSGraphicsContext(cgContext: ctx, flipped: false)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = ns
    let text = attributed(lines, font: job.font, size: job.size ?? 13, rtl: job.rtl ?? false, gray: 0)
    drawText(ctx, text, in: box.insetBy(dx: 56, dy: 56))
    NSGraphicsContext.restoreGraphicsState()
    ctx.endPDFPage()
}

func imagePage(_ ctx: CGContext, _ box: CGRect, _ image: CGImage, quality: Double) {
    // Re-encode as JPEG so the page is a scan-sized picture, not a lossless bitmap.
    let jpeg = jpegData(image, quality: quality)
    let src = CGImageSourceCreateWithData(jpeg as CFData, nil)!
    let img = CGImageSourceCreateImageAtIndex(src, 0, nil)!
    ctx.beginPDFPage(nil)
    ctx.draw(img, in: box)
    ctx.endPDFPage()
}

func loadImage(_ path: String) -> CGImage {
    let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil)!
    return CGImageSourceCreateImageAtIndex(src, 0, nil)!
}

func video(_ job: Job) async throws {
    let out = URL(fileURLWithPath: job.out)
    try? FileManager.default.removeItem(at: out)
    let silent = FileManager.default.temporaryDirectory.appendingPathComponent("fc-video-\(UUID().uuidString).mov")
    let w = job.width ?? 640, h = job.height ?? 360
    let seconds = job.seconds ?? 4
    let writer = try AVAssetWriter(outputURL: silent, fileType: .mov)
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
        AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: w, AVVideoHeightKey: h])
    let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32ARGB, kCVPixelBufferWidthKey as String: w, kCVPixelBufferHeightKey as String: h])
    writer.add(input)
    writer.startWriting()
    writer.startSession(atSourceTime: .zero)
    var frameJob = job
    frameJob.width = w; frameJob.height = h
    let image = pageImage(frameJob, lines: job.lines ?? [])
    let fps: Int32 = 2
    for i in 0..<Int(seconds * Double(fps)) {
        while !input.isReadyForMoreMediaData { try await Task.sleep(nanoseconds: 10_000_000) }
        var pb: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &pb)
        let buffer = pb!
        CVPixelBufferLockBaseAddress(buffer, [])
        let ctx = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: w, height: h, bitsPerComponent: 8,
                            bytesPerRow: CVPixelBufferGetBytesPerRow(buffer), space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue)!
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        CVPixelBufferUnlockBaseAddress(buffer, [])
        adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: fps))
    }
    input.markAsFinished()
    await writer.finishWriting()
    // Mux the sound (if any) and export to the wanted container.
    let comp = AVMutableComposition()
    let v = AVURLAsset(url: silent)
    let vTrack = try await v.loadTracks(withMediaType: .video).first!
    let vDur = try await v.load(.duration)
    var duration = vDur
    if let audio = job.audio {
        let a = AVURLAsset(url: URL(fileURLWithPath: audio))
        let aDur = try await a.load(.duration)
        duration = CMTimeMaximum(vDur, aDur)
        let aTrack = try await a.loadTracks(withMediaType: .audio).first!
        let ct = comp.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)!
        try ct.insertTimeRange(CMTimeRange(start: .zero, duration: aDur), of: aTrack, at: .zero)
    }
    let cv = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)!
    try cv.insertTimeRange(CMTimeRange(start: .zero, duration: vDur), of: vTrack, at: .zero)
    if duration > vDur { cv.scaleTimeRange(CMTimeRange(start: .zero, duration: vDur), toDuration: duration) }
    let export = AVAssetExportSession(asset: comp, presetName: AVAssetExportPresetMediumQuality)!
    let type: AVFileType = out.pathExtension.lowercased() == "mp4" ? .mp4 : .mov
    try await export.export(to: out, as: type)
    try? FileManager.default.removeItem(at: silent)
}

@main
struct Render {
    static func main() async throws {
        let spec = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
        let jobs = try JSONDecoder().decode([Job].self, from: spec)
        for job in jobs {
            switch job.kind {
            case "png":
                writePNG(pageImage(job, lines: job.lines ?? []), job.out)
            case "pdf":
                let (ctx, box) = pdfContext(job.out, password: job.password)
                for page in job.pages ?? [job.lines ?? []] { nativePage(ctx, box, job, page) }
                ctx.closePDF()
            case "pdfimg":
                let (ctx, box) = pdfContext(job.out, password: job.password)
                if let images = job.images {
                    for p in images { imagePage(ctx, box, loadImage(p), quality: job.jpegQuality ?? 0.6) }
                } else {
                    for page in job.pages ?? [] { imagePage(ctx, box, pageImage(job, lines: page), quality: job.jpegQuality ?? 0.6) }
                }
                ctx.closePDF()
            case "pdfmix":
                let (ctx, box) = pdfContext(job.out, password: nil)
                let pages = job.pages ?? []
                var native = job; native.size = 13
                nativePage(ctx, box, native, pages[0])
                imagePage(ctx, box, pageImage(job, lines: pages[1]), quality: job.jpegQuality ?? 0.6)
                ctx.closePDF()
            case "video":
                try await video(job)
            default:
                FileHandle.standardError.write(Data("unknown job kind \(job.kind)\n".utf8))
            }
            print("wrote \(job.out)")
        }
    }
}
