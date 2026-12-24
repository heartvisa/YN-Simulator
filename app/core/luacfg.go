package core

import (
	"fmt"
	"regexp"
	"strconv"
	"strings"
)

// The SETTINGS table at the top of a script: `key = value,` lines between "local SETTINGS = {" and "}".
func table(src string) (int, int, bool) {
	a := strings.Index(src, "local SETTINGS = {")
	if a < 0 {
		return 0, 0, false
	}
	b := strings.Index(src[a:], "\n}")
	if b < 0 {
		return 0, 0, false
	}
	return a, a + b + 1, true
}
func line(key string) *regexp.Regexp {
	return regexp.MustCompile(`(?m)^(\t` + regexp.QuoteMeta(key) + `\s*=\s*)([^,\n]+)(,)`)
}

func ReadSettings(src string, list []Setting) map[string]any {
	out := map[string]any{}
	a, b, ok := table(src)
	if !ok {
		return out
	}
	for _, s := range list {
		m := line(s.Key).FindStringSubmatch(src[a:b])
		if m == nil {
			continue
		}
		v := strings.TrimSpace(m[2])
		if s.Kind == "bool" {
			if v == "true" || v == "false" {
				out[s.Key] = v == "true"
			}
		} else if f, err := strconv.ParseFloat(v, 64); err == nil {
			out[s.Key] = f
		}
	}
	return out
}

// Clean gives a value as the script may have it, or an error. Nothing but a number in range or true/false gets in.
func (s Setting) Clean(v any) (string, error) {
	if s.Kind == "bool" {
		b, ok := v.(bool)
		if !ok {
			return "", fmt.Errorf("%s has to be on or off", s.Label)
		}
		return strconv.FormatBool(b), nil
	}
	f, ok := v.(float64)
	if !ok || f != f {
		return "", fmt.Errorf("%s has to be a number", s.Label)
	}
	lo, hi := s.Min/s.Scale, s.Max/s.Scale
	if f < lo {
		f = lo
	}
	if f > hi {
		f = hi
	}
	return strconv.FormatFloat(f, 'f', -1, 64), nil
}

func WriteSettings(src string, list []Setting, vals map[string]any) (string, error) {
	a, b, ok := table(src)
	if !ok {
		return src, fmt.Errorf("no settings found in that file")
	}
	t := src[a:b]
	for _, s := range list {
		v, has := vals[s.Key]
		if !has {
			continue
		}
		c, err := s.Clean(v)
		if err != nil {
			return src, err
		}
		re := line(s.Key)
		if !re.MatchString(t) {
			return src, fmt.Errorf("%s is not in that file", s.Key)
		}
		t = re.ReplaceAllString(t, "${1}"+c+"${3}")
	}
	return src[:a] + t + src[b:], nil
}
