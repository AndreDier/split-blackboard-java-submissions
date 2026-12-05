# split-submissions

A small Bash script for TAs and instructors who grade Java assignments submitted
through **Blackboard**. It takes the flat folder you get from Blackboard's
*Assignment File Download* and gives every student a tidy folder of their own, with
their Java code and their unit tests in separate subfolders.

Nothing is compiled or run, and your downloaded folder is never changed.

## Before and after

Blackboard downloads every file into one folder, prefixed with the assignment name,
the student's username and the attempt time:

```
gradebook_Lab7/
├── Lab 7_jdoe_attempt_2026-10-02-21-14-09.txt
├── Lab 7_jdoe_attempt_2026-10-02-21-14-09_Calc.java
├── Lab 7_jdoe_attempt_2026-10-02-21-14-09_CalcTest.java
├── Lab 7_jdoe_attempt_2026-10-02-21-14-09_data.txt
├── Lab 7_asmith_attempt_2026-10-01-18-40-55_Lab7.zip
└── ...
```

After `./split-submissions.sh gradebook_Lab7`:

```
gradebook_Lab7-split/
├── jdoe/
│   ├── src/Calc.java              Java code
│   ├── test/CalcTest.java         unit tests
│   ├── submission-note.txt        Blackboard's note: date, student comments, file list
│   └── data.txt                   any other files they submitted (data files, PDFs, ...)
└── asmith/
    └── ...
```

## Requirements

- **Bash 4.4 or newer**
- **GNU** `find`, `sort`, `cut`, `sed` and `grep` (standard on Linux)
- `unzip`

Linux and WSL work out of the box. macOS ships Bash 3.2 and BSD tools, so install
the GNU versions first, e.g. `brew install bash coreutils findutils gnu-sed grep`, and
put them ahead of the system tools on your `PATH`.

## Installation

```bash
git clone https://github.com/<your-account>/split-submissions.git
cd split-submissions
chmod +x split-submissions.sh
```

## Usage

```bash
./split-submissions.sh <submissions-folder> [output-folder]
```

- `submissions-folder`: the folder you unpacked Blackboard's download into.
- `output-folder` (optional): where the student folders go. Defaults to
  `<submissions-folder>-split`. It must be a different folder from the submissions.

Each student gets one line of output:

```
asmith                1 java,  0 test, no submission note
jdoe                  1 java,  1 test, other files: data.txt
```

## How files are sorted

- **Students** are recognised by the Blackboard file name
  `<Assignment>_<username>_attempt_<timestamp>_<original name>`.
  Files whose student can't be determined are skipped and reported.
- **Only the latest attempt** of each student is used.
- **Zips are extracted.** IDE and build leftovers (`.idea`, `.git`, `out/`, `bin/`,
  `target/`, `.class`, `.iml`) and Mac junk (`__MACOSX`, `._*`, `.DS_Store`) are
  skipped.
- **Test or code:** a `.java` file goes to `test/` if it imports JUnit (`org.junit...`)
  or uses `@Test`, `@ParameterizedTest` or `@RepeatedTest`. Every other `.java` file
  goes to `src/`.
- **File names:** the Blackboard prefix is removed. A Java file with a public class
  is renamed to match that class, so `Lab 7_jdoe_..._calc (1).java` becomes `Calc.java`.
  If the same class turns up twice, the newest copy is kept.
- **Other files** (data files, PDFs, ...) go in the student's folder itself, so a
  program that opens `data.txt` finds it when run from there. Name clashes are
  renamed, e.g. `input(2).txt`.
- **Submission note:** Blackboard's `.txt` note for the attempt is saved as
  `submission-note.txt`.
- **Re-running** the script rebuilds each student's folder from scratch.

## Running a student's program

```bash
cd gradebook_Lab7-split/jdoe
javac -d /tmp/jdoe src/*.java && java -cp /tmp/jdoe Main
```

Compiling into a separate folder keeps the student's folder free of `.class` files.

## Limitations

- Written for Blackboard's download naming. Other learning management systems
  (Canvas, Moodle, ...) name files differently and won't be recognised.
- Java files that declare a `package` are still placed in `src/`, but you may need to
  remove the `package` line, or recreate the package folders, to run them.
- Only Java code is sorted into `src/` and `test/`. Other languages end up with the
  other files in the student's folder.

## Privacy

Student submissions are education records (FERPA in the US). Don't commit
downloaded submissions or the generated folders to a repository. The included
`.gitignore` excludes `gradebook_*/`, `*-split/` and `*.zip` as a safeguard.

## License

Add a license of your choice (for example MIT) before publishing.
