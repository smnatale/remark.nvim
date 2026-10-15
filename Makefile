.PHONY: test lint fmt

test:
	@for spec in tests/*_spec.lua; do \
		echo "$$spec"; \
		nvim --headless --clean -l $$spec || exit 1; \
	done

lint:
	stylua --check .
	luacheck lua plugin tests

fmt:
	stylua .
