# EngineContext / TechStack / Resources

Holds `tech-stack-signatures.json` and related static detection rules bundled into `EngineContext` via SwiftPM `Bundle.module`. Separating signature rules from scanner logic keeps framework detection declarative and zero-hardcode. Access files here strictly through `Bundle.module`.
