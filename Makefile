# marathon for iOS: the everyday commands. Building and installing is `xtool dev`.
.PHONY: hooks assets icon check

# Commit hooks: no tooling attribution, no environment files, no keys (OpenSSF OSPS-BR-07.01).
hooks:
	git config core.hooksPath Scripts/hooks

# The Lucide icons and the marathon mark as SwiftUI shapes, from a marathon checkout next to this one.
assets:
	python3 -I Scripts/generate_assets.py --brand ../marathon/docs/images/brand \
		--lucide ../marathon/broker/webui/node_modules/lucide-react/dist/esm/icons

# Resources/AppIcon.png from the brand master.
icon:
	Scripts/render_app_icon.sh ../marathon/docs/images/brand/marathon-app-icon.svg

# What CI checks besides the iOS build: scripts parse, hooks run.
check:
	bash -n Scripts/*.sh
	sh -n Scripts/hooks/*
	python3 -I -m py_compile Scripts/generate_assets.py Scripts/appstore-prepare.py
