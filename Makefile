#   make test      unit tests
#   make app       build dist/Ajar.app
#   make install   build and install into /Applications
#   make release   ad-hoc signed dist/Ajar.zip for GitHub (no personal certificate inside)
#   make icons     redraw the icons
# Local signing identity: put SIGN_IDENTITY=<hash or name> into signing.local (not committed).
-include signing.local
export SIGN_IDENTITY
.PHONY: test app install release icons

test:
	swift test

app:
	tools/build-app.sh

install: app
	-pkill -x Ajar && sleep 1
	rm -rf /Applications/Ajar.app
	ditto dist/Ajar.app /Applications/Ajar.app
	open /Applications/Ajar.app

release:
	SIGN_IDENTITY=- tools/build-app.sh
	rm -f dist/Ajar.zip
	ditto -c -k --keepParent dist/Ajar.app dist/Ajar.zip

icons:
	swift tools/make-icons.swift
