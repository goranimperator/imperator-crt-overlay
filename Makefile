EXE_NAME = CRTImperator
APP_NAME = Imperator CRT Overlay
BUILD_DIR = build
DIST = dist
APP_BUNDLE = $(BUILD_DIR)/$(APP_NAME).app
CONTENTS = $(APP_BUNDLE)/Contents
MACOS = $(CONTENTS)/MacOS
RESOURCES = $(CONTENTS)/Resources
ZIP = $(DIST)/Imperator-CRT-Overlay-$(VERSION).zip

# Lowest macOS the app runs on. Kept at 13.0 so the app is not restricted to
# macOS 27 machines.
DEPLOYMENT_TARGET = 13.0

# AppKit picks the generation of every control it draws from the sdk field in
# LC_BUILD_VERSION, not from the macOS it is running on. swiftc stamps that
# field from -target, so a binary targeting 13.0 would draw macOS 13 era
# controls forever. Passing -platform_version explicitly stamps the real SDK
# while leaving the minimum where it is: minos 13.0, and the installed SDK
# (sdk 27.3 on Xcode 27.3).
SDK_VERSION = $(shell xcrun --sdk macosx --show-sdk-version)

# check-version, release and the build numbers come from imperator.mk, the release
# part every Imperator app shares (copied from the brandbook). Info.plist sits at
# the root here, and the release notes are a Markdown file.
PLIST = Info.plist
RELEASE_NOTES_FILE = release-notes.md

SWIFT_FILES = Sources/main.swift \
              Sources/AppDelegate.swift \
              Sources/OverlayWindow.swift \
              Sources/CRTMetalView.swift \
              Sources/CRTSettings.swift \
              Sources/StatusBarController.swift \
              Sources/MenuBarPanel.swift \
              Sources/UpdateChecker.swift

.PHONY: build run install clean dist readme-screenshot

build: $(SWIFT_FILES) Info.plist icon.icns menubar-icon.png menubar-icon@2x.png
	@mkdir -p "$(MACOS)" "$(RESOURCES)"
	swiftc $(SWIFT_FILES) \
		-o "$(MACOS)/$(EXE_NAME)" \
		-target arm64-apple-macos$(DEPLOYMENT_TARGET) \
		-Xlinker -platform_version -Xlinker macos \
		-Xlinker $(DEPLOYMENT_TARGET) -Xlinker $(SDK_VERSION) \
		-framework AppKit \
		-framework Metal \
		-framework MetalKit \
		-framework QuartzCore \
		-suppress-warnings \
		-O
	cp Info.plist "$(CONTENTS)/Info.plist"
	cp icon.icns "$(RESOURCES)/icon.icns"
	cp menubar-icon.png "$(RESOURCES)/menubar-icon.png"
	cp "menubar-icon@2x.png" "$(RESOURCES)/menubar-icon@2x.png"
	@xcrun actool Assets.xcassets --compile "$(RESOURCES)" --platform macosx --minimum-deployment-target $(DEPLOYMENT_TARGET) --output-partial-info-plist /dev/null 2>/dev/null || true
	@codesign --force --deep --sign - "$(APP_BUNDLE)"
	@echo "Build complete: $(APP_BUNDLE)"

run: build
	@open "$(APP_BUNDLE)"

install: build
	@pkill -x $(EXE_NAME) 2>/dev/null || true
	@sleep 0.5
	rm -rf "/Applications/$(APP_NAME).app"
	cp -R "$(APP_BUNDLE)" "/Applications/$(APP_NAME).app"
	@echo "Installed: /Applications/$(APP_NAME).app"
	open "/Applications/$(APP_NAME).app"

# Replace the README screenshots with the real panel, captured from its own window
# (material and corners included, not a render), once with Activate off and once
# on. Nothing is saved: the app runs with CRTSettings.isEphemeral. The terminal
# that runs it needs Screen Recording, because screencapture -l does the capture.
readme-screenshot: build
	@for state in off on; do \
		"$(MACOS)/$(EXE_NAME)" --readme-screenshot $$state > $(BUILD_DIR)/readme-shot.log & \
		pid=$$!; \
		for i in 1 2 3 4 5 6 7 8 9 10; do sleep 0.5; grep -q panel-window $(BUILD_DIR)/readme-shot.log && break; done; \
		win=$$(sed -n 's/^panel-window //p' $(BUILD_DIR)/readme-shot.log); \
		if [ -z "$$win" ]; then kill $$pid; echo "no panel window reported"; exit 1; fi; \
		screencapture -x -o -l $$win screenshots/panel-$$state.png; \
		kill $$pid; wait $$pid 2>/dev/null; \
		echo "Saved: screenshots/panel-$$state.png (window $$win)"; \
	done

clean:
	rm -rf $(BUILD_DIR) $(DIST)

# Distributable zip. Touches nothing in git and nothing on the remote.
dist: check-version
	@mkdir -p $(DIST)
	rm -f "$(ZIP)"
	$(MAKE) build
	@# Stamp the version into the built bundle rather than the source, so a test
	@# zip reports what it would ship as without dirtying the working tree.
	@# Editing Info.plist breaks the signature, so re-sign afterwards.
	/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $(VERSION)" "$(CONTENTS)/Info.plist"
	/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $(BUILD_NUMBER)" "$(CONTENTS)/Info.plist"
	codesign --force --deep --sign - "$(APP_BUNDLE)"
	ditto -c -k --sequesterRsrc --keepParent "$(APP_BUNDLE)" "$(ZIP)"
	@echo "Wrote $(ZIP)"

include imperator.mk
