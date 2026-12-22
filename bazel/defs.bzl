"""Documentation for a Rattle crate, made from its checked proof.

    load("@rattle_doc//bazel:defs.bzl", "rattle_doc")

    rattle_doc(name = "docs", crate = ":my_crate")

`bazel build :docs` gives `docs.json`, which `rattle_doc_site` puts together with others, and `docs.site/`, the pages of
this crate alone. It takes the crate's theorem as an input, so it proves the crate first. A crate that isn't proved,
or a rule with `proved = False`, gets pages that call nothing proved.
"""

load("@rattle//bazel:proofs.bzl", "ProofInfo")

_DocFactsInfo = provider(
    doc = "What the build says of a crate and of each crate below it.",
    fields = {
        "facts": "A depset of JSON objects, one for each crate, this one first.",
        "files": "A struct of this crate's root, sources, specs and proofs, or None.",
    },
)

def _crate_name(label):
    # A crate's helper targets add a dot and a suffix to its name, as Rattle's crate_name does.
    return label.name.partition(".")[0]

def _facts_impl(target, ctx):
    rule = ctx.rule
    below = [dep[_DocFactsInfo].facts for dep in getattr(rule.attr, "deps", []) if _DocFactsInfo in dep]
    if not hasattr(rule.attr, "root"):
        return [_DocFactsInfo(facts = depset(transitive = below), files = None)]
    fact = json.encode({
        "name": _crate_name(target.label),
        "target": str(target.label),
        "proved": ProofInfo in target and getattr(rule.attr, "proved", True),
        "unproved": getattr(rule.attr, "unproved", []),
        "axioms": getattr(rule.attr, "axioms", []),
        "foreign": getattr(rule.attr, "shims", None) != None,
    })
    files = struct(
        root = rule.file.root,
        srcs = rule.files.srcs,
        specs = getattr(rule.files, "specs", []),
        proofs = getattr(rule.files, "proofs", []),
    )
    return [_DocFactsInfo(facts = depset([fact], transitive = below, order = "preorder"), files = files)]

_facts = aspect(implementation = _facts_impl, attr_aspects = ["deps"])

def _folder(files, name):
    """The folder `name` of the package that holds these files, as they are named in a build step."""
    for file in files:
        at = file.path.rfind("/" + name + "/")
        if at >= 0:
            return file.path[:at + len(name) + 1]
    return None

def _doc_impl(ctx):
    crate = ctx.attr.crate
    info = crate[_DocFactsInfo]
    if info.files == None:
        fail("%s is no Rattle crate" % crate.label)
    name = _crate_name(crate.label)
    facts = ctx.actions.declare_file(ctx.label.name + ".build.json")
    ctx.actions.write(facts, '{"crates": [' + ", ".join(info.facts.to_list()) + "]}\n")
    out = ctx.actions.declare_file(ctx.label.name + ".json")
    files = info.files
    inputs = [facts, files.root] + files.srcs + files.specs + files.proofs
    words = ctx.actions.args()
    words.add("read")
    words.add("--crate", name)
    words.add("--library", "%s@%s" % (ctx.attr.library, ctx.attr.version))
    words.add("--root", files.root)
    for folder in ["specs", "lemmas"]:
        path = _folder(files.specs, folder)
        if path:
            words.add("--specs", path)
    if files.proofs:
        words.add("--proofs", _folder(files.proofs, "proofs"))
    if ctx.attr.proved and ProofInfo in crate:
        proof = crate[ProofInfo]

        # The theorem as an input: the pages can't be made until the proofs are checked, for this very source.
        words.add("--proof", proof.theorem)
        words.add("--contracts", proof.contracts)
        inputs += [proof.theorem, proof.contracts]
    words.add("--build", facts)
    for dep in ctx.attr.deps:
        dep_name = dep[OutputGroupInfo].rattle_doc_name.to_list()[0]
        json_file = dep[OutputGroupInfo].rattle_doc_json.to_list()[0]
        words.add("--dep", "%s=%s" % (dep_name.basename.removesuffix(".name"), json_file.path))
        inputs.append(json_file)
    if ctx.attr.source:
        words.add("--source", ctx.attr.source)
    words.add("--out", out)
    ctx.actions.run(
        executable = ctx.executable._rattle_doc,
        arguments = [words],
        inputs = inputs,
        outputs = [out],
        mnemonic = "RattleDoc",
        progress_message = "Reading %s for its documentation" % crate.label,
    )
    site = ctx.actions.declare_directory(ctx.label.name + ".site")
    ctx.actions.run(
        executable = ctx.executable._rattle_doc,
        arguments = ["site", "--title", ctx.attr.title or name, "--out", site.path, out.path],
        inputs = [out],
        outputs = [site],
        mnemonic = "RattleDocSite",
        progress_message = "Writing the pages of %s" % crate.label,
    )
    marker = ctx.actions.declare_file("%s.rattle_doc/%s.name" % (ctx.label.name, name))
    ctx.actions.write(marker, name)
    return [
        DefaultInfo(files = depset([out, site])),
        OutputGroupInfo(rattle_doc_json = depset([out]), rattle_doc_name = depset([marker])),
    ]

_rattle_doc = rule(
    implementation = _doc_impl,
    attrs = {
        "crate": attr.label(mandatory = True, aspects = [_facts], doc = "A rattle_library or rattle_binary."),
        "deps": attr.label_list(doc = "The rattle_doc targets of crates that this one uses."),
        "library": attr.string(mandatory = True),
        "version": attr.string(mandatory = True),
        "proved": attr.bool(default = True, doc = "False to make pages without checking the proofs. They call nothing proved."),
        "source": attr.string(doc = "Where the crate's folder can be read online, for links to each item's source."),
        "title": attr.string(),
        # The target configuration, as Rattle's own rules use, so that the standard library is built once.
        "_rattle_doc": attr.label(default = Label("//doc:rattle_doc"), executable = True, cfg = "target"),
    },
)

def rattle_doc(name, crate, library = None, version = None, **kwargs):
    """Documentation for `crate`, named after the Bazel module that declares it and its version."""
    _rattle_doc(
        name = name,
        crate = crate,
        library = library or native.module_name(),
        version = version or native.module_version() or "0.0.0",
        **kwargs
    )

def _site_impl(ctx):
    site = ctx.actions.declare_directory(ctx.label.name)
    files = [doc[OutputGroupInfo].rattle_doc_json.to_list()[0] for doc in ctx.attr.docs] + ctx.files.jsons
    ctx.actions.run(
        executable = ctx.executable._rattle_doc,
        arguments = ["site", "--title", ctx.attr.title, "--private", ctx.attr.private, "--out", site.path] + [file.path for file in files],
        inputs = files,
        outputs = [site],
        mnemonic = "RattleDocSite",
        progress_message = "Writing the site %s" % ctx.label,
    )
    return [DefaultInfo(files = depset([site]))]

rattle_doc_site = rule(
    implementation = _site_impl,
    doc = "One site of several crates' documentation, so that search covers them all.",
    attrs = {
        "docs": attr.label_list(mandatory = True, doc = "rattle_doc targets."),
        "jsons": attr.label_list(allow_files = [".json"], doc = "JSON files that `rattle-doc read` wrote by hand, such as for a library of AnTT alone."),
        "title": attr.string(default = "Rattle libraries"),
        "private": attr.string(default = "used", values = ["none", "used", "all"]),
        # The target configuration, as Rattle's own rules use, so that the standard library is built once.
        "_rattle_doc": attr.label(default = Label("//doc:rattle_doc"), executable = True, cfg = "target"),
    },
)
