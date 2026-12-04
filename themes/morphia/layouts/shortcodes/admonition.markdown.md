{{- /* The markdown output format's admonition: a blockquote led by the title in bold. */ -}}
{{- $type  := .Get "type"  | default "note" -}}
{{- $title := .Get "title" | default (title $type) -}}
{{- $lines := split (trim .Inner "\n") "\n" -}}
> **{{ $title }}**
>
{{ range $lines }}>{{ with . }} {{ . }}{{ end }}
{{ end -}}
