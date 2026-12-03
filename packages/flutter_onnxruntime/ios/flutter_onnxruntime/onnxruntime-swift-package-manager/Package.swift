// swift-tools-version: 5.9
// Kırpılmış kopya: github.com/masicai/onnxruntime-swift-package-manager @ 1.28.0 (MIT, LICENSE dosyası).
// Değişiklik: onnxruntime_extensions ürünü ve testler çıkarıldı. Asıl paket bu ikiliyi
// download.onnxruntime.ai'den indiriyor ve o sitenin sertifikası bozuk (3 Aralık 2026);
// kullanılmasa da SPM indirmeye çalıştığı için derleme düşüyordu.
// onnxruntime ikilisi aynı yerden (GitHub releases), aynı SHA256 kontrolüyle iner.
import PackageDescription

let package = Package(
    name: "onnxruntime",
    platforms: [.iOS(.v15), .macOS(.v14)],
    products: [
        .library(name: "onnxruntime", type: .static, targets: ["OnnxRuntimeBindings"]),
    ],
    dependencies: [],
    targets: [
        .target(name: "OnnxRuntimeBindings",
                dependencies: ["onnxruntime"],
                path: "objectivec",
                exclude: ["ReadMe.md", "format_objc.sh",
                          "ort_checkpoint.mm",
                          "ort_checkpoint_internal.h",
                          "ort_training_session_internal.h",
                          "ort_training_session.mm",
                          "include/ort_checkpoint.h",
                          "include/ort_training_session.h",
                          "include/onnxruntime_training.h"],
                cxxSettings: [
                    .define("SPM_BUILD"),
                ]),
        .binaryTarget(name: "onnxruntime",
                      url: "https://github.com/masicai/onnxruntime-swift-package-manager/releases/download/1.28.0/onnxruntime-libs-1.28.0.zip",
                      checksum: "7e031979787f2da0f3ff45d18431db93c4443033020b210413b287a855870c3c"),
    ],
    cxxLanguageStandard: .cxx17
)
