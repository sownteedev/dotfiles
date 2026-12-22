.pragma library

var colors = Object.create(null);

function register(color, labels) {
    for (const label of labels.split(" "))
        colors[label] = color;
}

register("#cf1834", "PDF FDF");
register("#1966c9", "DOC ODT OTT RTF WPS PAGES");
register("#cd4324", "PPT ODP OTP KEY");
register("#138055", "XLS ODS OTS CSV TSV NUM");
register("#5853ac", "ODG ODF ONE PUB VSD VSDX ACCDB MDB");
register("#4f6882", "TXT LOG MD MDX RST ORG TEX BIB EPUB MOBI AZW3 FB2");
register("#2464ae", "C H CC CPP C++ CXX HPP HXX CS FS VB TS MTS CTS ASM WASM WAT CU M MM");
register("#3876a0", "PY PYW PYI IPYNB R LUA PL SQL DB PARQ RMD MAT");
register("#976000", "JS MJS CJS JSON JSONC JSONL");
register("#007a92", "JSX TSX GO DART ASTRO DOCK");
register("#af4829", "RS JAVA CLASS JAR ZIG SWIFT HTML HTM SVEL GIT");
register("#7051ac", "KT KTS SCALA PHP CSS SCSS SASS LESS EX EXS HS GRDL");
register("#b32746", "RB ERB CR CLJ RED");
register("#15804f", "QML QRC PRO PRI VUE SH BASH ZSH FISH PS1 BAT CMD ENV");
register("#426483", "YAML YML TOML XML INI CFG CONF JSON5 LOCK KDL NIX MAKE BUILD CMAKE PROP DESK UNIT");
register("#986027", "ZIP RAR 7Z TAR GZ XZ BZ2 TGZ ZST LZ4 ISO DEB RPM APK");
register("#9c4079", "MP3 WAV FLAC AAC OGG M4A OPUS MID WMA");
register("#694dad", "MP4 MKV AVI MOV WEBM M4V MPEG MPG FLV WMV SRT VTT ASS");
register("#137973", "PNG JPG JPEG GIF WEBP AVIF BMP SVG TIFF TIF HEIC RAW PSD AI XCF EPS");
register("#694182", "TTF OTF WOFF WOFF2 EOT");

var aliases = {
    DOCX: "DOC", DOCM: "DOC", DOTX: "DOC", DOTM: "DOC",
    XLSX: "XLS", XLSM: "XLS", XLSB: "XLS", XLTX: "XLS", XLTM: "XLS",
    PPTX: "PPT", PPTM: "PPT", PPS: "PPT", PPSX: "PPT", POTX: "PPT",
    NUMBERS: "NUM", SQLITE: "DB", SQLITE3: "DB", PARQUET: "PARQ",
    SVELTE: "SVEL", CONFIG: "CONF", PROPERTIES: "PROP", GRADLE: "GRDL",
    CSPROJ: "CS", FSPROJ: "FS", VBPROJ: "VB", DESKTOP: "DESK", SERVICE: "UNIT",
    GITIGNORE: "GIT", GITATTRIBUTES: "GIT", GITMODULES: "GIT",
    BASHRC: "BASH", ZSHRC: "ZSH", PROFILE: "SH", EDITORCONFIG: "CFG"
};

function labelFor(fileName) {
    const name = fileName.toUpperCase();
    if (name === "MAKEFILE" || name === "GNUMAKEFILE")
        return "MAKE";
    if (name === "CMAKELISTS.TXT")
        return "CMAKE";
    if (name === "PKGBUILD")
        return "BUILD";
    if (name === "DOCKERFILE" || name.startsWith("DOCKERFILE.") || name === "CONTAINERFILE" || name.endsWith(".DOCKERFILE"))
        return "DOCK";
    if (name === ".ENV" || name.startsWith(".ENV."))
        return "ENV";

    const dot = name.lastIndexOf(".");
    if (dot < 0)
        return "FILE";
    const extension = name.slice(dot + 1);
    if (aliases[extension])
        return aliases[extension];
    return /^[A-Z0-9][A-Z0-9+#]{0,4}$/.test(extension) ? extension : "FILE";
}

function colorFor(label) {
    return colors[label] || "#59616e";
}
