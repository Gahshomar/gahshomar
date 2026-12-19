# C# bindings generator

The C# bindings of the core (`windows/GahshomarKit/Core/gahshomar_ffi.cs`, generated, not committed)
come from [uniffi-bindgen-cs](https://github.com/NordSecurity/uniffi-bindgen-cs). Its last
release targets UniFFI 0.32, while the core uses 0.33, whose metadata format and generator
API changed. `uniffi-0.33.patch` moves it to 0.33 (library mode only). `build-core` applies it
to the pinned commit in `windows/scripts/bindgen-commit.txt` and builds the tool once (CI caches it).
Drop the patch when upstream releases a 0.33 version.
