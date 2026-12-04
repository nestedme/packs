# Verify and build a pack with packctl from a Nested checkout.
#
#   make verify PACK=standard-builder NESTED_BACKEND=/path/to/cluster/backend
#   make build  PACK=standard-builder NESTED_BACKEND=/path/to/cluster/backend

ROOT := $(abspath $(dir $(lastword $(MAKEFILE_LIST))))
PACK ?= standard-builder
PACK_DIR := $(ROOT)/$(PACK)
DIST := $(ROOT)/dist
NESTED_BACKEND ?=

.PHONY: build verify list

list:
	@ls -1 $(ROOT) | grep -v '^\(dist\|Makefile\|README.md\)$$' || true

need-backend:
	@test -n "$(NESTED_BACKEND)" || (echo "Set NESTED_BACKEND to cluster/backend in a Nested checkout" && exit 1)
	@test -d "$(NESTED_BACKEND)" || (echo "NESTED_BACKEND is not a directory: $(NESTED_BACKEND)" && exit 1)

build: need-backend
	@test -f "$(PACK_DIR)/PACK.yaml" || (echo "missing $(PACK_DIR)/PACK.yaml" && exit 1)
	@mkdir -p "$(DIST)"
	@cd "$(NESTED_BACKEND)" && go run ./pkg/pack/cmd/packctl build -dir "$(PACK_DIR)" -out "$(DIST)"

verify: need-backend
	@test -f "$(PACK_DIR)/PACK.yaml" || (echo "missing $(PACK_DIR)/PACK.yaml" && exit 1)
	@cd "$(NESTED_BACKEND)" && go run ./pkg/pack/cmd/packctl verify -dir "$(PACK_DIR)"
