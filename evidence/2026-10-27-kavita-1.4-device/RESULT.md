# Kavita 1.4.13 on the iPhone 11, 27 Oct 2026

Device: iPhone 11, UDID `00008030-001524113E51402E`. Server: the local mock Kavita of
`evidence/2026-10-27-gate1-kavita-1.4/mock-server.py`, bound to the Mac at `192.168.0.10:8787`.

## Steps that pass

| Step | Result |
|---|---|
| Copy the APK to Documents and pick it | Import sheet shows 1.4.13, library 1.4, APK SHA-256 `ba0e7b69…`, signer `7ce04da7…` |
| Trust and install | Installed list shows `eu.kanade.tachiyomi.extension.all.kavita`, All · 1.4.13, Trusted |
| Dex conversion on the phone | `extension.jar` 312 KB next to the unchanged APK; index records 221 classes, `dexSites=673 patchedSites=0` |
| Source creation | Three sources: Kavita (1), (2), (3) |
| Source preferences | The OPDS url saves; the extension's own listeners derive `APIURL` and `APIKEY` |
| HTTP | `POST /api/Plugin/authenticate` 200, `/api/series/all-v2` 200, `/api/Series/volumes` 200, `/api/Reader/image` 200 |
| Catalogue | The source lists `Test Series` |
| Details | Title, description, source url, `1 chapter` |
| Chapter | `Volume 1 Chapter 1`, 1 page |
| Reader | `Page 1 / 1`, the image node drawn |

`extension-index.json` is the device registry entry. It includes the three sources and the signer.

## The two failures that are now closed

1. `kotlin.reflect.jvm.internal.KotlinReflectionInternalError: Unresolved class: interface java.util.List`.
   `ClosureBuilder` copied only a short list of resources and dropped `*.kotlin_builtins`, so kotlin-reflect
   could not map `java.util.List` to `kotlin.collections.List`. The jar now keeps those files, and the same
   reflective serializer decodes the catalogue.
2. `java.lang.NumberFormatException: For input string: "null"` when the reader asked for pages. The engine built
   a bare `SChapter` from the url only; Kavita builds the page request from the chapter name and number. The
   `pages` call now takes the whole chapter identity.

## Fixed on the way

1. `EngineSupport.factoryName`: a manifest value `.KavitaFactory` resolves inside the APK package.
   Before, the install failed with `ClassNotFoundException: /KavitaFactory`.
2. `Engine.releaseExtension`: a saved source preference drops the cached sources, because Kavita reads
   its address in the constructor.

## What it does not prove

- A real Kavita server. The mock returns fixed JSON and one 1×1 page, so the reader screen is black.
- Three APKs and an iPad run. That is Gate 3.
