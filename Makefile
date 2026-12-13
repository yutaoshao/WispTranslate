BUILD ?= build/Local.noindex
APP = $(BUILD)/WispTranslate.app
BIN = $(APP)/Contents/MacOS/WispTranslate
SRC = $(wildcard Sources/*.m)
CC = xcrun clang -Os -fobjc-arc -Wall -Wextra -Werror -mmacosx-version-min=14.0 -ISources -framework Cocoa -framework ApplicationServices -framework Security

.PHONY: all test install
all: $(BIN)

$(BIN): $(SRC) Sources/Wisp.h Sources/Info.plist Sources/Wisp.icns Makefile
	mkdir -p "$(@D)" "$(APP)/Contents/Resources"
	cp Sources/Info.plist "$(APP)/Contents/"
	cp Sources/Wisp.icns "$(APP)/Contents/Resources/"
	$(CC) $(SRC) -o "$@"
	strip -x "$@"
	codesign --force --sign - "$(APP)"
	codesign --verify --strict "$(APP)"

install: all
	mkdir -p "$(HOME)/Applications"
	ditto "$(APP)" "$(HOME)/Applications/WispTranslate.app"
	open "$(HOME)/Applications/WispTranslate.app"

test: all
	$(CC) Tests/SelectionTests.m Sources/Selection.m -o "$(BUILD)/selection-tests"
	"$(BUILD)/selection-tests"
	$(CC) Tests/PanelTests.m $(filter-out Sources/main.m,$(SRC)) -o "$(BUILD)/panel-tests"
	CFFIXED_USER_HOME="$$(mktemp -d "$(abspath $(BUILD))/panel-home.XXXXXXXX")" "$(BUILD)/panel-tests"
	$(CC) Tests/TranslationTests.m Sources/Translation.m Sources/Config.m -o "$(BUILD)/translation-tests"
	python3 Tests/translation_http.py "$(BUILD)/translation-tests"
	$(CC) Tests/ConfigTests.m Sources/Config.m -o "$(BUILD)/config-tests"
	"$(BUILD)/config-tests"
