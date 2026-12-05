"""Build the offline CSE487 guide from the course runbook."""
from base64 import b64encode
from html import escape, unescape
from io import BytesIO
import json
from pathlib import Path
import re
from urllib.parse import unquote, urlsplit
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

import mistune
from mistune.plugins.task_lists import task_lists


SITE = Path(__file__).resolve().parent
PLAN = SITE.parent / 'track2-work-plan'
RUNBOOK = PLAN / 'mint-runbook'
CORE = [
    ('00-decisions', 'Scope & proposal', 'Agree on roles, scope, and the CA policy.'),
    ('01-mint-network', 'Isolate your VMs', 'Prepare Linux Mint and connect two isolated guests.'),
    ('02-ca', 'Certificate authorities', 'Build the offline root and online issuing CA.'),
    ('03-https', 'HTTPS services', 'Serve the portal and publish signed status lists.'),
    ('04-mtls', 'Branch mutual TLS', 'Enroll branch devices and test upload refusals.'),
    ('05-lifecycle', 'Certificate lifecycle', 'Renew certificates and rehearse status outages.'),
    ('06-pdf', 'Signed PDF reports', 'Sign and verify synthetic reports.'),
    ('07-deliver', 'Test & submit', 'Gather evidence, record the demo, and submit.'),
]
EXTENSIONS = [
    ('x1-acme', 'ACME renewal', 'Renew a certificate while HTTPS stays available.'),
    ('x2-token', 'Token-backed CA', 'Issue certificates with a non-extractable key.'),
    ('x3-pq', 'Post-quantum readiness', 'Inventory cryptography and test hybrid TLS if supported.'),
    ('x4-audit', 'Issuance audit', 'Log certificate issuance and alert on policy violations.'),
    ('x5-ssh', 'SSH certificates', 'Test certificate-only login and expiration.'),
    ('x6-ocsp', 'OCSP stapling', 'Measure status behavior during responder loss.'),
]


def route_for(path):
    if path == RUNBOOK / 'README.md':
        return 'runbook'
    if path == PLAN / 'README.md':
        return 'work-plan'
    return path.stem if path.is_relative_to(RUNBOOK) else f'plan-{path.stem}'


def plain(text):
    return unescape(re.sub(r'<[^>]*>', '', text)).strip()


def slug(text):
    return re.sub(r'[^\w\- ]', '', text.strip().lower()).replace(' ', '-')


DOCS = {path.resolve(): route_for(path) for path in sorted(PLAN.rglob('*.md'))}


class Renderer(mistune.HTMLRenderer):
    def __init__(self, source):
        super().__init__(escape=True)
        self.source = source
        self.route = DOCS[source]
        self.title = ''
        self.outline = []
        self.ids = set()
        self.links = []
        self.checks = 0

    def heading(self, text, level, **attrs):
        title = plain(text)
        if level == 1 and not self.title:
            self.title = title
            return ''
        base = slug(title)
        anchor = base
        suffix = 1
        while anchor in self.ids:
            anchor = f'{base}-{suffix}'
            suffix += 1
        self.ids.add(anchor)
        self.outline.append({'id': anchor, 'title': title, 'level': level})
        return f'<h{level} id="{self.route}--{escape(anchor)}" tabindex="-1">{text}</h{level}>\n'

    def link(self, text, url, title=None):
        parts = urlsplit(url)
        if parts.scheme or parts.netloc:
            return super().link(text, url, title)
        dest = (self.source.parent / unquote(parts.path)).resolve() if parts.path else self.source
        if dest == RUNBOOK / 'kit':
            return super().link(text, '#resources', title)
        if dest == SITE / 'index.html':
            return super().link(text, '#home', title)
        if dest not in DOCS:
            raise ValueError(f'{self.source.name}: unresolved local link {url}')
        self.links.append((DOCS[dest], parts.fragment))
        href = f'#guide/{DOCS[dest]}' + (f'/{parts.fragment}' if parts.fragment else '')
        return super().link(text, href, title)

    def block_code(self, code, info=None):
        label = escape((info or 'text').split()[0])
        return (f'<div class="code-block"><div class="code-bar"><span>{label}</span>'
                '<button type="button" class="copy" aria-label="Copy code">Copy</button></div>'
                f'<pre><code>{escape(code)}</code></pre></div>\n')


def task_item(renderer, text, checked=False):
    renderer.checks += 1
    inline = text.removeprefix('<p>').removesuffix('</p>\n') if text.startswith('<p>') else text
    return (f'<li class="task-item"><label><input type="checkbox" data-check="{renderer.route}:{renderer.checks}"'
            f'{" checked" if checked else ""}><span>{inline}</span></label></li>\n')


def tasks(md):
    task_lists(md)
    md.renderer.register('task_list_item', task_item)


def package_kit():
    out = BytesIO()
    with ZipFile(out, 'w') as archive:
        for path in sorted((RUNBOOK / 'kit').rglob('*')):
            if not path.is_file() or path.is_symlink() or any(p.startswith('.') or p == '__pycache__' for p in path.relative_to(RUNBOOK).parts):
                continue
            if path.suffix.lower() not in {'.py', '.sh', '.cnf', '.conf', '.env', '.html', '.txt', '.service', '.timer', ''}:
                raise ValueError(f'Unexpected file in the distributable kit: {path.name}')
            data = path.read_bytes()
            if re.search(rb'-----BEGIN [A-Z ]*PRIVATE KEY-----', data):
                raise ValueError(f'Private key material found in {path.name}')
            info = ZipInfo(path.relative_to(RUNBOOK).as_posix())
            info.compress_type = ZIP_DEFLATED
            archive.writestr(info, data)
    return b64encode(out.getvalue()).decode('ascii')


def build():
    articles, renderers, metadata = [], {}, {}
    for source, route in DOCS.items():
        renderer = renderers[route] = Renderer(source)
        md = mistune.create_markdown(renderer=renderer, plugins=['table', tasks])
        body = md(source.read_text(encoding='utf-8'))
        metadata[route] = {'title': renderer.title, 'outline': renderer.outline}
        articles.append(f'<article class="guide" id="guide-{route}" data-guide="{route}" hidden>{body}</article>')

    for renderer in renderers.values():
        for route, anchor in renderer.links:
            if anchor and anchor not in renderers[route].ids:
                raise ValueError(f'{renderer.source.name}: unresolved link #{route}/{anchor}')

    tests = re.findall(r'^\| (TC-\d+) \| (.*?) \| (.*?) \|$',
                       (PLAN / '08-tests-demo-submission.md').read_text(encoding='utf-8'), re.M)
    tests.extend([
        ('TC-25', 'Duplicate upload · R6', 'A retry returns the same receipt and stores no extra row.'),
        ('TC-26', 'Unenrolled device · R6', 'A valid but unenrolled branch certificate is refused with no new row.'),
        ('TC-27', 'PDF status outage · R8', 'The genuine report is not verified while status is unavailable and verifies after recovery.'),
    ])
    if [key for key, *_ in tests] != [f'TC-{i:02d}' for i in range(1, 28)]:
        raise ValueError('The test matrix no longer matches the tracker IDs.')

    values = {
        'CSS': (SITE / 'styles.css').read_text(encoding='utf-8'),
        'JS': (SITE / 'site.js').read_text(encoding='utf-8'),
        'DATA': json.dumps({'core': CORE, 'extensions': EXTENSIONS, 'guides': metadata, 'tests': tests}, ensure_ascii=False).replace('<', '\\u003c'),
        'GUIDES': '\n'.join(articles),
        'KIT': package_kit(),
    }
    page = (SITE / 'template.html').read_text(encoding='utf-8')
    (SITE / 'index.html').write_text(re.sub(r'@@(\w+)@@', lambda m: values[m[1]], page), encoding='utf-8')
    print(f'Built {SITE / "index.html"} with {len(articles)} guides and the lab kit.')


if __name__ == '__main__':
    build()
