# --------------------------------------------------------------------
# !\file manifest.awk
# !\brief Validate dependency declarations and query their original lines.
# Copyright (c) 2026. Colin J.D. Stewart. All rights reserved
# --------------------------------------------------------------------
function trim(s) {
    sub(/^[ \t]+/, "", s)
    sub(/[ \t]+$/, "", s)
    return s
}
function error(msg) {
    print (user_config ? FILENAME : file) ":" FNR ": " msg > "/dev/stderr"
    failed = 1
    exit 2
}
function boolean(key,v) {
    if (v != "true" && v != "false") error(key " must be true or false")
}
BEGIN {
    root = "dependencies"
    if (!file) file = ".deps"
}
{
    line = $0
    if (FNR == 1) sub(/^\357\273\277/, "", line)
    sub(/\r$/, "", line)
    if (line ~ /[\r\000]/) error("invalid control character")
    line = trim(line)
    if (line == "" || line ~ /^#/) next
    eq = index(line, "=")
    if (!eq) error("expected name = value")
    name = trim(substr(line,1,eq-1))
    value = trim(substr(line,eq+1))
    if (name !~ /^(@[a-z][a-z0-9_-]*|[A-Za-z0-9][A-Za-z0-9_.-]*)$/) error("invalid name")
    if ((user_config SUBSEP tolower(name)) in seen) error("duplicate declaration " name)
    seen[user_config,tolower(name)] = 1
    if (user_config && substr(name,1,1)!="@") error("only global settings are allowed")
    if (value == "") error("empty value for " name)
    if (substr(name,1,1) == "@") {
        if (value ~ /[[:cntrl:]]/) error("invalid control character")
        if (index(value,"|")) error("unexpected | in " name)
        if (user_config && (name=="@destination" || name=="@cache") && value !~ /^(~($|\/)|\/|[A-Za-z]:|\\)/)
            value=ENVIRON["MS_CONFIG_DIR"] "/" value
        if (lock) {
            if (name != "@version" || value != "1") error("unsupported lock setting")
        } else if (query == "override") error("only path overrides are supported in .deps.local")
        else if (name == "@destination") root = value
        else if (name == "@recursive" || name == "@offline") boolean(name,value)
        else if (name == "@links") {
            if (value !~ /^(auto|none|symlink|junction)$/) error("invalid @links")
            links = value
        } else if (name != "@cache") error("unknown setting " name)
        settings[name] = value
        next
    }
    for (key in p) delete p[key]
    count = split(value,parts,/[|]/)
    for (i=1; i<=count; i++) {
        colon = index(parts[i],":")
        if (!colon) error("expected key:value for " name)
        key = trim(substr(parts[i],1,colon-1))
        v = trim(substr(parts[i],colon+1))
        if (key in p) error("duplicate property " key)
        if (lock && key !~ /^(git|branch|tag|commit|recursive|platform|default)$/) error("invalid lock property " key)
        if (key !~ /^(path|git|branch|tag|commit|cache|destination|recursive|optional|platform)$/ &&
            !(lock && key == "default")) error("unknown property " key)
        if (v == "") error("empty " key)
        if (v ~ /[[:cntrl:]]/) error("control character in " key)
        if (key ~ /^(optional|recursive|default)$/) boolean(key,v)
        if (key == "platform" && v !~ /^(linux|darwin|windows|all)$/) error("invalid platform")
        if (key == "commit" && (v !~ /^[0-9a-fA-F]+$/ || (length(v)!=40 && length(v)!=64)))
            error("commit must be a full Git object ID")
        if (key == "git" && tolower(v) ~ /^https?:\/\/[^\/]*@/) error("use a credential helper for HTTP authentication")
        p[key] = v
    }
    if (!("path" in p || "git" in p)) error(name " needs path or git")
    if ("path" in p && "cache" in p) error("cache conflicts with path")
    selectors = ("branch" in p) + ("tag" in p) + ("commit" in p)
    if (lock) {
        if (("default" in p) && p["default"] != "true") error("invalid default selector")
        if (!("commit" in p && "git" in p) || selectors + ("default" in p) > 2) error("invalid lock record")
    } else if (selectors > 1) error("choose only one of branch, tag or commit")
    if (!("git" in p) && (selectors || "recursive" in p || "cache" in p)) error("Git properties require git")
    names[++n] = name
    dest[name] = p["destination"]
    if (query == "override" && (count != 1 || !("path" in p))) error("expected a path-only local override")
    if (query == "plan" || query == "override") {
        for (key in p) data[name,key] = p[key]
    }
    if ((":" name) == (":" wanted)) {
        number = FNR
        path = p["path"]
        fields = count
    }
}
END {
    if (failed) exit 2
    if (lock && settings["@version"] != "1") error("missing @version = 1")
    if (ENVIRON["MS_DESTINATION"]!="" && apply_options) root=ENVIRON["MS_DESTINATION"]
    sub(/\/+$/, "", root)
    if (query=="cache") print settings["@cache"]
    for (i=1; i<=n; i++) {
        name = names[i]
        if (dest[name] == "") dest[name] = root "/" name
        d = tolower(dest[name])
        sub(/\/+$/, "", d)
        if (d in used) error("duplicate destination for " name)
        used[d] = 1
        if (query == "list") print name
        if (query == "override") print name "|" data[name,"path"]
        if (query == "plan") {
            cache = data[name,"cache"]
            recursive = data[name,"recursive"]
            if (cache == "") cache = settings["@cache"]
            if (recursive == "") recursive = settings["@recursive"]
            print name "|" dest[name] "|" data[name,"path"] "|" data[name,"git"] "|" \
                data[name,"branch"] "|" data[name,"tag"] "|" data[name,"commit"] "|" \
                data[name,"optional"] "|" data[name,"platform"] "|" cache "|" \
                recursive "|" settings["@offline"] "|" links "|" data[name,"default"]
        }
    }
    if (query == "line" && number) print number
    if (query == "root") print root
    if (query == "destination" && number) print dest[wanted]
    if (query == "init" && (links == "" || links == "auto") && fields == 1 && path == ENVIRON["INIT_PATH"] &&
        dest[wanted] == root "/makeshift2") print root
}
