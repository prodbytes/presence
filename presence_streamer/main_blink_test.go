package main

import (
	"context"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

// fakePython stands in for python3: "-m venv DIR" makes DIR/bin/pip, a
// script that notes what it's asked to install in DIR/installs.
const fakePython = `#!/bin/sh
[ "$1" = "-m" ] && [ "$2" = "venv" ] || exit 9
mkdir -p "$3/bin"
printf '#!/bin/sh\necho "$@" >> "%s/installs"\n' "$3" > "$3/bin/pip"
chmod +x "$3/bin/pip"
`

// blinkpy is installed once, at the version wanted, and installed again
// over an older one (a streamer updated from a release that had 0.25.9,
// whose clip list Blink no longer answers).
func TestBlinkpyIsInstalledOnceAndAgainForANewVersion(t *testing.T) {
	dir := t.TempDir()
	python := filepath.Join(dir, "python3")
	if err := os.WriteFile(python, []byte(fakePython), 0o755); err != nil {
		t.Fatal(err)
	}
	venv := filepath.Join(dir, "blink-venv")
	said := 0
	logf := func(string, ...any) { said++ }
	// As an older release left it.
	if err := os.MkdirAll(venv, 0o700); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(venv, ".blinkpy-0.25.9"), nil, 0o600); err != nil {
		t.Fatal(err)
	}
	for i := 0; i < 2; i++ {
		if err := ensureBlinkpy(context.Background(), python, venv, logf); err != nil {
			t.Fatal(err)
		}
	}
	data, err := os.ReadFile(filepath.Join(venv, "installs"))
	if err != nil {
		t.Fatal(err)
	}
	installs := strings.Split(strings.TrimSpace(string(data)), "\n")
	if len(installs) != 1 || !strings.HasSuffix(installs[0], "blinkpy=="+blinkpyVersion) ||
		!strings.HasPrefix(installs[0], "install ") {
		t.Fatalf("installs: %q", installs)
	}
	if _, err := os.Stat(filepath.Join(venv, ".blinkpy-"+blinkpyVersion)); err != nil {
		t.Fatal("not marked installed")
	}
	if said != 1 {
		t.Fatalf("said %d times", said)
	}
	if blinkpyVersion == "0.25.9" {
		t.Fatal("0.25.9 asks Blink's old clip list, which answers no clips")
	}
}
