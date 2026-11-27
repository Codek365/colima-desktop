.PHONY: build run check app install clean

build:
	swift build

run:
	swift run ColimaDesktop

check:
	swift run ColimaDesktopCheck --live

app:
	./scripts/bundle-app.sh

install: app
	rm -rf "/Applications/Colima Desktop.app"
	cp -R "dist/Colima Desktop.app" "/Applications/Colima Desktop.app"
	@echo "Installed to /Applications/Colima Desktop.app"

clean:
	swift package clean
	rm -rf dist
