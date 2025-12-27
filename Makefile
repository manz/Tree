.PHONY: extensions clean

# Build Ghostery extension for Safari/WebKit
extensions:
	@echo "Building Ghostery extension..."
	cd Dependencies/Ghostery && npm ci && npm run build safari
	@echo "Copying built extension to GhosteryExtension/"
	rm -rf GhosteryExtension
	cp -R Dependencies/Ghostery/dist GhosteryExtension
	@echo "Done! GhosteryExtension is ready."

clean:
	rm -rf GhosteryExtension
	cd Dependencies/Ghostery && rm -rf node_modules dist
