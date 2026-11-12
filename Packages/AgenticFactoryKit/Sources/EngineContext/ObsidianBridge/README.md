# EngineContext / ObsidianBridge

Synchronizes `.context/.obsidian/graph.json` color groups and builds `obsidian://open` deep-link URIs for seamless visual graph inspection. Operates idempotently on context directories without polluting tracked Markdown nodes. Launching the external app itself is delegated to `PlatformServices`.
