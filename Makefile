BLINK_CMP_PATH ?= $(HOME)/.local/share/nvim/lazy/blink.cmp

.PHONY: test
test:
	BLINK_CMP_PATH="$(BLINK_CMP_PATH)" nvim --headless -u NONE \
		--cmd 'set lines=45 columns=150' -c 'luafile tests/run.lua'
