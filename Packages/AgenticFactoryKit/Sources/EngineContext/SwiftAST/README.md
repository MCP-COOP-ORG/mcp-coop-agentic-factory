# EngineContext / SwiftAST

Contains `SwiftASTSymbolScanner`, a zero-dependency lexical state machine extracting Swift declarations (`struct`, `class`, `actor`, `enum`, `protocol`, `func`) and `#L` line ranges in sub-15ms passes. Used by both context graph enrichment and `@`-mention symbol resolution. Heavy `@concurrent` batch scans run off the main actor.
