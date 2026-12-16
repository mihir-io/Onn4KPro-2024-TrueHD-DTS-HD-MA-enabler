"""Package the YOC-only native Auto module with the one-shot ManualFormats helper."""
from argparse import ArgumentParser
from pathlib import Path
from subprocess import run
from tempfile import TemporaryDirectory
from zipfile import ZIP_DEFLATED, ZipFile


def main():
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("--d8-jar", required=True, type=Path)
    parser.add_argument("--java-bin", type=Path, help="JDK bin directory if Java is not on PATH")
    args = parser.parse_args()
    root = Path(__file__).resolve().parent
    module = root / "module"
    properties = dict(line.split("=", 1) for line in
                      (module / "module.prop").read_text(encoding="utf-8").splitlines())
    output = root / "build"
    output.mkdir(exist_ok=True)
    archive = output / f'onn-truehd-dtshd-{properties["version"]}.zip'
    java = str(args.java_bin / "java") if args.java_bin else "java"
    javac = str(args.java_bin / "javac") if args.java_bin else "javac"
    with TemporaryDirectory() as temp:
        folder = Path(temp)
        run([javac, "--release", "8", "-d", temp, str(root / "src/ManualFormats.java")],
            check=True)
        run([java, "-cp", str(args.d8_jar), "com.android.tools.r8.D8", "--min-api", "26",
             "--output", temp, str(folder / "ManualFormats.class")], check=True)
        files = sorted(p for p in module.rglob("*") if p.is_file())
        for file in files:
            if file.suffix in {".so", ".apk", ".dex"} or b"\r" in file.read_bytes():
                raise ValueError(f"Unexpected binary or CRLF in {file}")
        with ZipFile(archive, "w", compression=ZIP_DEFLATED) as package:
            for file in files:
                package.write(file, file.relative_to(module).as_posix())
            package.write(folder / "classes.dex", "manual.dex")
    print(archive)


if __name__ == "__main__":
    main()
