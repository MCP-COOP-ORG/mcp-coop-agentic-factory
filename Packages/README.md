# Packages

Root container for local Swift Package Manager packages that enforce compile-time modular boundaries across the application. Hosting internal modules here rather than inside a monolithic Xcode target guarantees unidirectional dependencies, parallel builds, and fast hostless unit testing. Do not place standalone source files or third-party checkouts directly in this directory.
