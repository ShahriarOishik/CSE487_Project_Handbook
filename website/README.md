# CSE487 interactive lab guide

Open [`index.html`](index.html) directly in a browser. It is a single self-contained file: the rendered instructions, interactive tools, CSS, JavaScript, and downloadable lab kit are embedded. You can copy the one file to a guest or share it with your group. The Markdown runbook remains the source of truth.

Start at **Overview**, choose **Setup planner**, then follow Stages 00–07 in order. The **Extension picker** links to X1–X6 and calculates the Excellent-band target for the selected group size. Use **Test tracker** for a local completion record, then link observed evidence in your official A7 sheet. **Resources & kit** contains the kit ZIP, policy and doctor guides. Search with **Ctrl+K** (or **Cmd+K**).

Settings, test statuses and tab checkmarks are stored in the current browser profile. A copied HTML file or another browser can have a separate progress history. The output ZIP contains templates and scripts; follow Stage 01 for any required package downloads. Get the official Mini Project Brief and Rubric for the course's submission requirements.

## Rebuild after editing the runbook

From the project directory, install the renderer into a build environment:

```bash
python3 -m venv .website-venv
```

```bash
.website-venv/bin/python -m pip install -r website/requirements.txt
```

```bash
.website-venv/bin/python website/build.py
```

The generator checks local guide/section links and embeds the scripts/configs from `track2-work-plan/mint-runbook/kit/`. The browser does not need Python or the source files. If you prefer serving it over HTTP for local development, pass `website` as the directory:

```bash
python3 -m http.server 8000 --bind 127.0.0.1 --directory website
```
