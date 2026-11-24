SHELL := /bin/sh

BIN := tg-ws-proxy
LOCAL_BIN := build/$(BIN)
GO_LOCAL_CACHE := $(CURDIR)/build/.gocache
comma := ,
BATS ?= bats
BATS_FLAGS ?= --print-output-on-failure
BATS_VERBOSE_FLAGS ?= --print-output-on-failure --show-output-of-passing-tests
MARKDOWNLINT ?= npx --yes markdownlint-cli

-include .env

# Support existing .env aliases for local binary runs.
MODE ?= $(if $(PROXY_MODE),$(PROXY_MODE),socks5)
HOST ?= $(LISTEN_HOST)
PORT ?= $(if $(LISTEN_PORT),$(LISTEN_PORT),1080)
USERNAME ?= $(SOCKS_USERNAME)
PASSWORD ?= $(SOCKS_PASSWORD)
SECRET ?= $(MT_SECRET)
IP ?= $(MT_LINK_IP)
CF_FIRST ?= $(CF_PROXY_FIRST)
ifeq ($(strip $(value CF_BALANCE)),)
CF_BALANCE := 0
endif

BIN_FLAGS = \
	--mode $(MODE) \
	--port $(PORT) \
	$(if $(HOST),--host $(HOST),) \
	$(if $(SECRET),--secret $(SECRET),) \
	$(if $(IP),--link-ip $(IP),) \
	$(if $(PPROF_ADDR),--pprof-addr $(PPROF_ADDR),) \
	$(foreach dc_ip,$(subst $(comma), ,$(strip $(DC_IPS))),--dc-ip $(dc_ip)) \
	$(if $(POOL_SIZE),--pool-size $(POOL_SIZE),) \
	$(if $(USERNAME),--username $(USERNAME) --password $(PASSWORD),) \
	$(if $(CF_PROXY),--cf-proxy,) \
	$(if $(CF_FIRST),--cf-proxy-first,) \
	$(if $(CF_BALANCE),--cf-balance,) \
	$(if $(CF_DOMAIN),--cf-domain $(CF_DOMAIN),) \
	$(if $(VERBOSE),--verbose,)

.PHONY: help build run profile-pprof profile-pprof-leakcheck test test-go test-go-leak test-go-compile test-shell test-shell-verbose test-shell-ci-local test-shell-file fmt-shell lint-shell lint-md fmt-md clean install-git-hooks \
	socks5-auth-cf socks5-auth-cf-first socks5-auth-cf-bin socks5-auth-cf-first-bin link-socks5-auth link-socks5-noauth

help:
	@printf '%s\n' \
		'make build        - build $(LOCAL_BIN)' \
		'make run          - build and run the local binary' \
		'make run PPROF_ADDR=127.0.0.1:6060 - run binary with pprof enabled' \
		'make profile-pprof PPROF_ADDR=127.0.0.1:6060 STEPS=3 LABELS=baseline,load,after_restart - capture and compare pprof steps' \
		'make profile-pprof PPROF_ADDR=127.0.0.1:6060 STEPS=5 LABELS=baseline,load,cooldown,restart,after_restart_cooldown STRICT_EXIT=1 - fail on likely leak candidate' \
		'make profile-pprof-leakcheck PPROF_ADDR=127.0.0.1:6060 - run the standard 5-step leak check scenario' \
		'make socks5-auth-cf - start SOCKS5 with auth from .env, CF on' \
		'make socks5-auth-cf-first - start SOCKS5 with auth from .env, CF first and balance on' \
		'make socks5-auth-cf-bin - run binary directly with SOCKS5 auth from .env, CF on' \
		'make socks5-auth-cf-first-bin - run binary directly with SOCKS5 auth from .env, CF first and balance on' \
		'make link-socks5-auth - print tg://socks link with auth' \
		'make link-socks5-noauth - print tg://socks link without auth' \
		'make test-go      - go -C src test ./...' \
		'make test-go-leak - run Go tests with goleak checks enabled' \
		'make test-go-compile - compile Go packages and tests without running test cases' \
		'make test-shell   - run bats tests from ./test' \
		'make test-shell-verbose - run bats tests with verbose output' \
		'make test-shell-ci-local - run shell tests in local ubuntu docker like CI' \
		'make test-shell-file TEST=test/openwrt_service.bats - run one bats file' \
		'make test         - run Go and bats tests' \
		'make fmt-shell    - format all shell scripts with shfmt (writes in place)' \
		'make lint-shell   - check shell formatting with shfmt (diff, non-zero exit if unformatted)' \
		'make lint-md      - check README.md with markdownlint (MARKDOWNLINT=markdownlint to use global install)' \
		'make fmt-md       - auto-fix README.md with markdownlint --fix' \
		'make install-git-hooks - enable local pre-commit hook that runs make test' \
		'' \
		'You can override vars inline, for example:' \
		'make run MODE=socks5 PORT=1081 USERNAME=alice PASSWORD=secret VERBOSE=1'

build:
	mkdir -p "$(dir $(LOCAL_BIN))"
	go -C src build -o "$(abspath $(LOCAL_BIN))" ./cmd/tg-ws-proxy

run: build
	$(LOCAL_BIN) $(BIN_FLAGS)

profile-pprof:
	sh scripts/profile-pprof.sh --addr "http://$(if $(PPROF_ADDR),$(PPROF_ADDR),127.0.0.1:6060)" --steps "$(if $(STEPS),$(STEPS),3)" $(if $(LABELS),--labels "$(LABELS)",) $(if $(SLEEP),--sleep "$(SLEEP)",) $(if $(TOP),--top "$(TOP)",) $(if $(OUT),--out "$(OUT)",) $(if $(KEEP_RAW),--keep-raw,) $(if $(STRICT_EXIT),--strict-exit,)

profile-pprof-leakcheck:
	$(MAKE) profile-pprof PPROF_ADDR="$(if $(PPROF_ADDR),$(PPROF_ADDR),127.0.0.1:6060)" STEPS="$(if $(STEPS),$(STEPS),5)" LABELS="$(if $(LABELS),$(LABELS),baseline,load,cooldown,restart,after_restart_cooldown)" TOP="$(if $(TOP),$(TOP),8)" $(if $(SLEEP),SLEEP="$(SLEEP)",) $(if $(OUT),OUT="$(OUT)",) KEEP_RAW="$(if $(KEEP_RAW),$(KEEP_RAW),1)" STRICT_EXIT=1

socks5-auth-cf: MODE := socks5
socks5-auth-cf: SECRET :=
socks5-auth-cf: CF_PROXY := 1
socks5-auth-cf: CF_FIRST := 0
socks5-auth-cf: CF_BALANCE := 1
socks5-auth-cf: CF_DOMAIN :=
socks5-auth-cf: run

socks5-auth-cf-first: MODE := socks5
socks5-auth-cf-first: SECRET :=
socks5-auth-cf-first: CF_PROXY := 1
socks5-auth-cf-first: CF_FIRST := 1
socks5-auth-cf-first: CF_BALANCE := 1
socks5-auth-cf-first: CF_DOMAIN :=
socks5-auth-cf-first: run

socks5-auth-cf-bin: socks5-auth-cf
socks5-auth-cf-bin: POOL_SIZE := 16

socks5-auth-cf-first-bin: socks5-auth-cf-first
socks5-auth-cf-first-bin: POOL_SIZE := 16

link-socks5-auth: MODE := socks5
link-socks5-auth: SECRET :=
link-socks5-auth:
	@printf 'tg://socks?server=%s&port=%s%s%s\n' \
		'$(IP)' '$(PORT)' \
		'$(if $(USERNAME),&user=$(USERNAME),)' \
		'$(if $(PASSWORD),&pass=$(PASSWORD),)'

link-socks5-noauth: MODE := socks5
link-socks5-noauth: SECRET :=
link-socks5-noauth: USERNAME :=
link-socks5-noauth: PASSWORD :=
link-socks5-noauth:
	@printf 'tg://socks?server=%s&port=%s\n' '$(IP)' '$(PORT)'

test: test-go test-shell

test-go:
	go -C src test ./...

test-go-leak:
	GOCACHE="$(GO_LOCAL_CACHE)" go -C src test ./cmd/tg-ws-proxy ./internal/...

test-go-compile:
	GOCACHE="$(GO_LOCAL_CACHE)" go -C src test -run TestNonExistent ./...

test-shell:
	$(BATS) $(BATS_FLAGS) test

test-shell-verbose:
	$(BATS) $(BATS_VERBOSE_FLAGS) test

test-shell-ci-local:
	sh ./scripts/run-shell-tests-ci-local.sh

test-shell-file:
	@test -n "$(TEST)" || { printf '%s\n' 'TEST is required, for example: make test-shell-file TEST=test/openwrt_service.bats'; exit 1; }
	$(BATS) $(BATS_FLAGS) "$(TEST)"

fmt-shell:
	shfmt -w -i 4 install.sh scripts test

lint-shell:
	shfmt -d -i 4 install.sh scripts test

lint-md:
	$(MARKDOWNLINT) README.md

fmt-md:
	$(MARKDOWNLINT) --fix README.md

# if need to uninstall (git config --local --unset core.hooksPath))
install-git-hooks:
	git config --local core.hooksPath .githooks
	chmod +x .githooks/pre-commit
	@printf '%s\n' 'Installed local git hooks: pre-commit will run make test'

clean:
	rm -f $(LOCAL_BIN)
