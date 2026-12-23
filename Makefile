.PHONY: build test verify clean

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

clean:
	rm -rf bin dist verification/.bin
