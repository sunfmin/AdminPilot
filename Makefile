.PHONY: test build install

test:
	./Tests/Shell/check.zsh
	swift test --package-path Packages/AdminPilotKit

build:
	xcodegen generate --quiet
	xcodebuild -quiet -project AdminPilot.xcodeproj -scheme AdminPilotMac -configuration Release \
	  -destination 'platform=macOS' -derivedDataPath .build/release \
	  -clonedSourcePackagesDirPath .build/gate/packages CODE_SIGN_IDENTITY=- build

install: build
	./Scripts/install.sh .build/release/Build/Products/Release/AdminPilot.app
