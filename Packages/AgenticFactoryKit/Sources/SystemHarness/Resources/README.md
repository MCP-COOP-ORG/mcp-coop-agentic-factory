# SystemHarness / Resources

Root SwiftPM resource directory processed into `SystemHarness`'s `Bundle.module` archive at build time. It isolates static prompt templates, cognitive topology definitions, and default agent configurations from executable code. Access all files inside this folder exclusively through `Bundle.module` rather than `Bundle.main`.
