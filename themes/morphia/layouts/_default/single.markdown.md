{{- /* The plain Markdown copy of a page that opts into the markdown output format (see hugo.toml).
       Shortcodes are rendered through their markdown templates, and every inline link outside fenced code is written
       as its text followed by the bare URL in parentheses, since the copy is read as text rather than rendered. Images
       are left alone. Relative links are made absolute: to the target's own Markdown copy when it has one, and to its
       HTML page otherwise. Links to a heading on the same page point at that heading in this copy. */ -}}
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
    {{- range findRESubmatch `(!?)\[((?:[^\[\]]|\[[^\]]*\])*)\]\(([^)\s]+)(?:\s+"[^"]*")?\)` $segment -}}
      {{- if not (index . 1) -}}
        {{- $text := index . 2 -}}
        {{- $resolved := index . 3 -}}
        {{- if not (findRE `^[a-z][a-z0-9+.-]*:` $resolved) -}}
          {{- $parts := split ($base.ResolveReference (urls.Parse $resolved)).String "#" -}}
          {{- $address := index $parts 0 -}}
          {{- $resolved = index $markdownCopies $address | default $address -}}
          {{- with index $parts 1 -}}{{- $resolved = printf "%s#%s" $resolved . -}}{{- end -}}
        {{- end -}}
        {{- $plain := cond (eq $text $resolved) $resolved (printf "%s (%s)" $text $resolved) -}}
        {{- $segment = replace $segment (index . 0) $plain -}}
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
