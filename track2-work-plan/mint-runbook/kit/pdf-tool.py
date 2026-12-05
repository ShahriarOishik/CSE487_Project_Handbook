"""Create synthetic PDFs, sign locally, and check against current signed status."""

import argparse
import getpass
from pathlib import Path

from asn1crypto import crl, pem
from pyhanko.keys import load_cert_from_pemder
from pyhanko.pdf_utils.incremental_writer import IncrementalPdfFileWriter
from pyhanko.pdf_utils.reader import PdfFileReader
from pyhanko.sign import signers
from pyhanko.sign.validation import validate_pdf_signature
from pyhanko.sign.validation.settings import KeyUsageConstraints
from pyhanko.sign.validation.status import SignatureCoverageLevel
from pyhanko_certvalidator import ValidationContext
from reportlab.pdfgen import canvas


def report(output):
    if output.exists():
        raise FileExistsError(output)
    page = canvas.Canvas(str(output), pageCompression=0)
    page.drawString(70, 755, 'Dhrubotara Diagnostics | SYNTHETIC TRAINING REPORT')
    page.drawString(70, 725, 'Report reference: LAB-PDF-001')
    page.drawString(70, 695, 'Result: NORMAL')
    page.drawString(70, 665, 'Check the electronic signature before relying on this file.')
    page.save()


def sign(source, output, key, cert, issuer):
    if output.exists():
        raise FileExistsError(output)
    password = getpass.getpass('Document signer passphrase: ').encode()
    signer = signers.SimpleSigner.load(key, cert, [issuer], key_passphrase=password, prefer_pss=True)
    if signer is None:
        raise ValueError('Cannot open signing key or certificate.')
    with source.open('rb') as original, output.open('xb') as signed:
        signers.sign_pdf(
            IncrementalPdfFileWriter(original),
            signature_meta=signers.PdfSignatureMetadata(field_name='ReportSignature', md_algorithm='sha256'),
            signer=signer,
            output=signed,
        )


def edit(source, output):
    data = source.read_bytes()
    old = b'Result: NORMAL'
    new = b'Result: URGENT'
    if data.count(old) != 1 or len(old) != len(new):
        raise ValueError('Expected one editable synthetic result of equal length.')
    with output.open('xb') as modified:
        modified.write(data.replace(old, new, 1))


def verify(source, root, issuing_crl, root_crl, fixture):
    def load_crl(path):
        _, _, der = pem.unarmor(path.read_bytes())
        return crl.CertificateList.load(der)

    context = ValidationContext(
        trust_roots=[load_cert_from_pemder(root)],
        allow_fetching=False,
        crls=[load_crl(issuing_crl), load_crl(root_crl)],
        revocation_mode='require',
    )
    with source.open('rb') as original:
        signatures = PdfFileReader(original).embedded_regular_signatures
        if len(signatures) != 1 or signatures[0].field_name != 'ReportSignature':
            print('NOT VERIFIED — required report signature is missing or ambiguous.')
            return 1
        signature = signatures[0]
        subject = signature.signer_cert.subject.native.get('common_name')
        expected = 'signer-revoke.dhrubotara.test' if fixture else 'pathologist.dhrubotara.test'
        print(f'Signer: {subject} | Expected: {expected}')
        result = validate_pdf_signature(
            signature, signer_validation_context=context,
            key_usage_settings=KeyUsageConstraints(
                key_usage={'digital_signature', 'non_repudiation'}, match_all_key_usages=True,
                extd_key_usage={'1.3.6.1.5.5.7.3.36'},
            ),
        )
        # The lab accepts a final report with one signature covering the whole
        # file, including no later revisions that a PDF tool might permit.
        if (not result.intact or not result.valid or not result.docmdp_ok
                or result.coverage != SignatureCoverageLevel.ENTIRE_FILE):
            print('CHANGED OR INVALID — do not use this copy.')
            return 1
        if result.revoked:
            print('SIGNER OR CERTIFICATE CHAIN REVOKED — do not rely on this report.')
            return 1
        if not result.bottom_line or subject != expected:
            print('NOT VERIFIED — trust, status or expected signer did not match.')
            return 1
    print('VERIFIED — intact document, expected signer, trusted with current status.')
    return 0


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest='command', required=True)
    argspec = {
        'report': ('output',),
        'sign': ('source', 'output', 'key', 'cert', 'issuer'),
        'edit': ('source', 'output'),
        'verify': ('source', 'root', 'issuing_crl', 'root_crl'),
    }
    for command, paths in argspec.items():
        p = sub.add_parser(command)
        for path in paths:
            p.add_argument(path, type=Path)
        if command == 'verify':
            p.add_argument('--fixture', action='store_true')
    args = vars(parser.parse_args())
    command = args.pop('command')
    try:
        return globals()[command](**args)
    except Exception as exc:
        if command == 'verify':
            print(f'NOT VERIFIED — cannot complete the check ({type(exc).__name__}).')
            return 1
        raise


if __name__ == '__main__':
    raise SystemExit(main())
