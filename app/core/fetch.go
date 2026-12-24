package core

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"io"
	"net/http"
	"os"
	"path"
	"path/filepath"
	"time"
)

// Get is the maker's own download: one exact file, checked before it is opened.
type Get struct {
	URL, Sha string
	Size     int64
}

func gh(repo, tag, file, sum string, size int64) *Get {
	return &Get{"https://github.com/" + repo + "/releases/download/" + tag + "/" + file, sum, size}
}

var client = &http.Client{CheckRedirect: func(r *http.Request, via []*http.Request) error {
	if len(via) > 8 || (r.URL.Scheme != "https" && via[0].URL.Scheme == "https") {
		return errors.New("odd redirect")
	}
	return nil
}}

var errNet = errors.New("I couldn't download that. Check your internet and try again.")

// Fetch downloads to a folder and gives the file's path. step gets how much is in.
func Fetch(g *Get, dir string, step func(int64)) (string, error) {
	c, stop := context.WithTimeout(context.Background(), 15*time.Minute)
	defer stop()
	q, err := http.NewRequestWithContext(c, "GET", g.URL, nil)
	if err != nil {
		return "", err
	}
	q.Header.Set("User-Agent", "YNSimulator/"+AppVersion)
	r, err := client.Do(q)
	if err != nil {
		return "", errNet
	}
	defer r.Body.Close()
	if r.StatusCode == 404 || r.StatusCode == 410 {
		return "", errors.New("The maker took that version down. Press Page to get the newest one yourself.")
	}
	if r.StatusCode != 200 {
		return "", errNet
	}
	if err = os.MkdirAll(dir, 0o755); err != nil {
		return "", err
	}
	p := filepath.Join(dir, path.Base(g.URL))
	f, err := os.Create(p)
	if err != nil {
		return "", err
	}
	h, buf, n := sha256.New(), make([]byte, 64<<10), int64(0)
	for err == nil {
		var k int
		k, err = r.Body.Read(buf)
		n += int64(k)
		if n > g.Size {
			err = io.ErrUnexpectedEOF
		}
		_, _ = h.Write(buf[:k])
		if _, x := f.Write(buf[:k]); x != nil {
			err = x
		}
		step(n)
	}
	_ = f.Close()
	if err != io.EOF {
		_ = os.Remove(p)
		if n > g.Size {
			return "", errors.New("That file isn't the one this setup was made with, so I threw it away.")
		}
		return "", errNet
	}
	if hex.EncodeToString(h.Sum(nil)) != g.Sha {
		_ = os.Remove(p)
		return "", errors.New("That file isn't the one this setup was made with, so I threw it away.")
	}
	return p, nil
}
