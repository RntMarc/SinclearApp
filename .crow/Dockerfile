# Pre-warmed CI image built via .crow/ci-image.yml and pushed to Forgejo Registry.
# Includes Web SDK + Android SDK platforms/CMake requested by transitive plugins
# so CI runs do not re-download them on every pipeline.
FROM mobiledevops/flutter-sdk-image:latest

RUN flutter config --enable-web \
    && flutter precache --web

RUN yes | sdkmanager --licenses >/dev/null || true \
    && sdkmanager \
        "platforms;android-34" \
        "platforms;android-35" \
        "cmake;3.22.1"
