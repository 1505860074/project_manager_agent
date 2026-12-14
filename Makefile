PREFIX ?= $(HOME)/.local
BINDIR := $(PREFIX)/bin
REPO   := $(CURDIR)
STAMP  := $(shell date +%Y%m%d)

.PHONY: help install uninstall test selfcheck

help:
	@echo "make install    把 pm / git-begin / git-finish 软链到 $(BINDIR)"
	@echo "make uninstall  移除软链（原有的 .bak-* 备份保留）"
	@echo "make test       在 /tmp/opencode 里跑端到端测试"
	@echo "make selfcheck  对当前仓库运行 pm doctor"

install:
	@mkdir -p "$(BINDIR)"
	@for f in pm git-begin git-finish; do \
	  dst="$(BINDIR)/$$f"; src="$(REPO)/bin/$$f"; \
	  if [ -e "$$dst" ] && [ ! -L "$$dst" ]; then \
	    mv "$$dst" "$$dst.bak-$(STAMP)"; \
	    echo "已备份 $$dst → $$dst.bak-$(STAMP)"; \
	  fi; \
	  ln -sfn "$$src" "$$dst"; \
	  echo "已链接 $$dst → $$src"; \
	done
	@command -v pm >/dev/null 2>&1 && pm --version || echo "提示: $(BINDIR) 不在 PATH 里"

uninstall:
	@for f in pm git-begin git-finish; do \
	  if [ -L "$(BINDIR)/$$f" ]; then rm -f "$(BINDIR)/$$f"; echo "已移除 $(BINDIR)/$$f"; fi; \
	done
	@echo "备份文件（*.bak-*）保留在 $(BINDIR)"

test:
	@bash tests/run.sh

selfcheck:
	@pm doctor --dir "$(REPO)"
