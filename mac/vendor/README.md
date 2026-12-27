# Vendored code

`katex.min.js` is KaTeX 0.19.3 (MIT, see `KATEX-LICENSE`), unmodified from the npm package's `dist` folder. Margin uses only its MathML output, which needs no stylesheet or fonts. `main.swift` adds it to each page with a `WKUserScript`. To update it, replace the file and run `./mac/test.sh`.
