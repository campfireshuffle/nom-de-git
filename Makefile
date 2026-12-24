.PHONY: build test verify release clean

build:
	go build -trimpath -o bin/ndg ./cmd/ndg

# Quick checks. No Docker needed.
test:
	@unformatted=$$(gofmt -l .); test -z "$$unformatted" || { echo "gofmt needed:"; echo "$$unformatted"; exit 1; }
	go vet ./...
	go vet -tags ndgbreak ./...
	go test ./...
	verification/design.sh

# Everything that runs in a throwaway container; needs Docker. The macOS cases run only on GitHub Actions.
# Each check runs on the shipped build, which must pass, and on every mutant, which must be caught.
verify: test
	verification/spikes/run.sh --doctor
	verification/gh-differential/run.sh
	verification/gh-differential/run.sh --mutants

# make release VERSION=v1.2.3, on a clean main. Refuses unless both workflows passed on this very commit: pull
# requests don't wait for the macOS cases, releases do.
release:
	@echo "$(VERSION)" | grep -qE '^v[0-9]+\.[0-9]+\.[0-9]+$$' || { echo "usage: make release VERSION=v1.2.3"; exit 1; }
	@git fetch -q origin main && test "$$(git rev-parse HEAD)" = "$$(git rev-parse origin/main)" && test -z "$$(git status --porcelain)" || \
		{ echo "not a clean checkout of origin/main"; exit 1; }
	@for w in ci.yml macos.yml; do \
		r=$$(gh run list --workflow $$w --branch main --commit "$$(git rev-parse HEAD)" --limit 1 --json conclusion --jq '.[0].conclusion'); \
		test "$$r" = success || { echo "$$w has not passed on this commit ($${r:-no result yet})"; exit 1; }; done
	git tag -a $(VERSION) -m $(VERSION)
	git push origin $(VERSION)
	GITHUB_TOKEN=$$(gh auth token) goreleaser release --clean

clean:
	rm -rf bin dist verification/.bin
