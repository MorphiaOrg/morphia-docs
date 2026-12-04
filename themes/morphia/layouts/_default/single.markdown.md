{{- /* The plain Markdown copy of a page that opts into the markdown output format (see hugo.toml).
       Shortcodes are rendered through their markdown templates, and every relative inline link outside fenced code is
       made absolute: to the target's own Markdown copy when it has one, and to its HTML page otherwise. Links to a
       heading on the same page stay as they are. */ -}}
{{- $page := . -}}
{{- $base := urls.Parse .Permalink -}}
{{- $markdownCopies := dict -}}
{{- range site.Pages -}}
  {{- $html := .Permalink -}}
  {{- with .OutputFormats.Get "markdown" -}}
    {{- $markdownCopies = merge $markdownCopies (dict $html .Permalink) -}}
  {{- end -}}
{{- end -}}
{{- /* Splitting on fence openers and closers leaves prose at the even indexes and fenced code at the odd ones. */ -}}
{{- $segments := slice -}}
{{- range $i, $segment := split .RenderShortcodes "\n```" -}}
  {{- if modBool $i 2 -}}
    {{- range findRESubmatch `\]\(([^)\s]+)((?:\s+"[^"]*")?)\)` $segment -}}
      {{- $href := index . 1 -}}
      {{- if not (or (hasPrefix $href "#") (findRE `^[a-z][a-z0-9+.-]*:` $href)) -}}
        {{- $parts := split ($base.ResolveReference (urls.Parse $href)).String "#" -}}
        {{- $address := index $parts 0 -}}
        {{- $resolved := index $markdownCopies $address | default $address -}}
        {{- with index $parts 1 -}}{{- $resolved = printf "%s#%s" $resolved . -}}{{- end -}}
        {{- $segment = replace $segment (index . 0) (printf "](%s%s)" $resolved (index . 2)) -}}
      {{- end -}}
    {{- end -}}
    {{- with findRE `\{\{[<%]|<div class="` $segment 1 -}}
      {{- errorf "%s: the Markdown copy still has HTML or shortcode markup (%s); give the shortcode a markdown template" $page.File.Path (index . 0) -}}
    {{- end -}}
  {{- end -}}
  {{- $segments = $segments | append $segment -}}
{{- end -}}
# {{ .Title }}

{{ trim (delimit $segments "\n```") "\n" }}
