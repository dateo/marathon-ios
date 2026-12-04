# marathon for iOS: the everyday commands. Building and installing is `xtool dev`.
.PHONY: hooks assets icon licences check

# Commit hooks: no tooling attribution, no environment files, no keys (OpenSSF OSPS-BR-07.01).
hooks:
	git config core.hooksPath Scripts/hooks

# The Lucide icons, the agents' brand icons and the marathon mark as SwiftUI shapes, from a marathon checkout next to this one.
assets:
	python3 -I Scripts/generate_assets.py --brand ../marathon/docs/images/brand \
		--lucide ../marathon/broker/webui/node_modules/lucide-react/dist/esm/icons \
		--brand-icons ../marathon/broker/webui/src/lib/brandicons.js

# Resources/AppIcon.png from the brand master.
icon:
	Scripts/render_app_icon.sh ../marathon/docs/images/brand/marathon-app-icon.svg

# The licence texts the app shows under Settings › Licences, copied from the root.
licences:
	cp LICENSE Sources/Marathon/Resources/Licences/LICENSE.txt
	cp NOTICE Sources/Marathon/Resources/Licences/NOTICE.txt
	cp THIRD-PARTY-NOTICES.md Sources/Marathon/Resources/Licences/THIRD-PARTY-NOTICES.md

# What CI checks besides the iOS build: scripts parse, hooks run, the app's
# licence copies match the root (run `make licences` if they do not).
check:
	cmp LICENSE Sources/Marathon/Resources/Licences/LICENSE.txt
	cmp NOTICE Sources/Marathon/Resources/Licences/NOTICE.txt
	cmp THIRD-PARTY-NOTICES.md Sources/Marathon/Resources/Licences/THIRD-PARTY-NOTICES.md
	bash -n Scripts/*.sh
	sh -n Scripts/hooks/*
	python3 -I -m py_compile Scripts/generate_assets.py Scripts/appstore-prepare.py
