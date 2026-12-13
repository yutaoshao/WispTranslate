BUILD ?= build
APP = $(BUILD)/WispTranslate.app
BIN = $(APP)/Contents/MacOS/WispTranslate
CC = xcrun clang
FLAGS = -Os -fobjc-arc -Wall -Wextra -Werror -mmacosx-version-min=14.0 -framework Cocoa -framework ApplicationServices -framework Security

.PHONY: all test
all: $(BIN)

$(BIN): main.m Selection.m Selection.h Translation.m Translation.h Language.h Info.plist Makefile
	mkdir -p "$(@D)"
	plutil -lint Info.plist
	cp Info.plist "$(APP)/Contents/"
	$(CC) $(FLAGS) main.m Selection.m Translation.m -o "$@"
	strip -x "$@"
	codesign --force --sign - "$(APP)"
	codesign --verify --strict "$(APP)"

test: all
	$(CC) $(FLAGS) -I. Tests/SelectionTests.m Selection.m -o "$(BUILD)/selection-tests"
	"$(BUILD)/selection-tests"
	$(CC) $(FLAGS) -I. Tests/PanelTests.m Selection.m Translation.m -o "$(BUILD)/panel-tests"
	"$(BUILD)/panel-tests"
	$(CC) $(FLAGS) -I. Tests/TranslationTests.m Translation.m -o "$(BUILD)/translation-tests"
	python3 Tests/translation_http.py "$(BUILD)/translation-tests"
