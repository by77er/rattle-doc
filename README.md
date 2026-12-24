# rattle-doc

Documentation for libraries written in [Rattle](https://github.com/anthropics/rattle), in the shape of rustdoc, with
what is proved of each function and what those proofs rest on.

This is a research project. It is unofficial, isn't affiliated with Anthropic, and isn't meant for production.

**The pages it made for our libraries: <https://by77er.github.io/rattle-doc/>**

Each function gets one label:

| Label | Means |
|---|---|
| Proved | The build that made the page checked the crate's proofs, and they rest on nothing beyond Rattle. |
| Proved, assuming | The same, but the proofs rest on axioms or on the contracts of foreign functions, which the page lists. |
| Not proved | It has a contract, but no checked proof of it was given. |
| No contract | Nothing to prove: no clause, and no mark such as `#[total]`. |

Beside that it says whether a function may panic, may never end, or may do IO. Contracts come first in the author's
words, then as "You must ensure" (`requires`) and "You get" (`ensures`), with the definitions that they use from
`specs/` ready to open in place. Each crate has a page on what it rests on: axioms, foreign code and unproved modules,
of the crate and of every crate below it.

## Use

```starlark
# MODULE.bazel
bazel_dep(name = "rattle_doc", version = "0.1.0", dev_dependency = True)
git_override(
    module_name = "rattle_doc",
    remote = "https://github.com/by77er/rattle-doc.git",
    commit = "...",
)

# BUILD.bazel, beside the crate
load("@rattle_doc//bazel:defs.bzl", "rattle_doc")

rattle_doc(name = "docs", crate = ":my_crate")
```

`bazel build :docs` checks the crate's proofs if they aren't checked yet, and gives `docs.json` and `docs.site/`, the
pages of that crate alone. `rattle_doc_site(name = "site", docs = [":docs", …])` puts several crates into one site, so
that search covers them all and their pages link to each other.

**No proof, no "proved".** The rule takes the crate's theorem as an input, so the pages can't be made until Rattle has
checked the proofs of this very source. It also hands over what the build knows of every crate below: whether each is
proved, its unproved modules, its axioms, and whether it has foreign code. Given `proved = False`, or a crate that isn't
proved, every page says "not proved". And each contract on a page is compared with the text in the contracts file that
the build checked: if they differ, nothing is written.

The program can also be run by hand:

```
rattle-doc read --crate NAME --library MODULE@VERSION [--root src/lib.rt] [--specs DIR]... [--proofs DIR]...
                [--contracts FILE] [--proof FILE] [--build FILE] [--dep NAME=FILE]... [--source URL] --out docs.json
rattle-doc site [--title TEXT] [--private none|used|all] --out DIR LIBRARY.json...
```

`read` with only `--specs` reads a library written in AnTT alone, such as rattle-wasm. `--private used`, the default,
shows a private item only if a public item's signature or contract names it.

## What is proved

| Claim | |
|---|---|
| The label is the one that the table above gives | Proved: `doc_core::label::label` has a contract that says exactly that (`core/specs/Labels.antt`) |
| Text can't break out into HTML: what is written has no `<`, `>`, `"` or `'` | Proved of `doc_core::escape::escape`, through which the site writer puts every text. That nothing reaches a page by another way is by reading `doc/src/site.rt`, not proved |
| `doc_core` never panics and always ends | Proved |
| The program as a whole never panics | Not proved. It uses Rattle's own parser, whose proofs take a machine of their own, so `//doc:rattle_doc` is built with `proved = False` |

The command line is read by [rattle-args](https://github.com/by77er/rattle-args), whose reading is proved.

## What it doesn't do yet

- Run the examples in comments.
- Warn about contracts that are known to mislead, or show what changed between versions.
- Look names up with `antt tokens`. Names in contracts are found by the module's `ghost { from M use … }` lines and the
  text of `specs/`: a name imported from a module of the crate that can't be found there is marked, never guessed.

## Building

It needs a checkout of Rattle at commit `3237c1496` of `anthropics/rattle`, built as its README says, at
`../ext/rattle/rattle` beside this folder. Another place can be given with `--override_module=rattle=/path/to/rattle/rattle`.

```
bazel build //doc:rattle_doc     # the program
bazel build //core:doc_core      # the proved part, with its proofs
bazel build //pages:site         # the pages of our libraries at their release tags, which proves each of them
```

The last one fetches the libraries from GitHub and proves them all, which takes a while and several GB of memory.
rattle-wasm is written in AnTT alone and has no Bazel module, so its JSON is made by `pages/wasm.sh` from a checkout.

## Licence

Apache-2.0, as Rattle. Copyright 2026 the rattle-doc authors.
