# PlatformServices / Speech

Wraps Apple's on-device `SpeechAnalyzer` pipeline behind the `SpeechTranscribing` domain contract for low-latency voice prompt dictation. Audio session management and speech recognition permissions remain encapsulated inside this adapter. UI controls in `FeatureChat` interact only with the streamed transcription states.
