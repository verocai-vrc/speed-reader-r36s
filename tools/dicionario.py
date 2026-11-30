#!/usr/bin/env python3
"""Converte um dicionário do reader.dict (formato DictFile, .df ou .df.bz2) para o formato do leitor.

Uso: python3 tools/dicionario.py ENTRADA LANG SAIDA_DIR [--max-acepcoes N]

Grava em SAIDA_DIR:
  LANG.dat   verbetes em texto simples, um depois do outro (UTF-8). Cada verbete: a palavra; "~ pronúncia" (se houver);
             para cada classe, "# Classe" e as acepções "1. ...", "   a. ...", "      i. ...", com uma linha em branco
             entre as classes.
  LANG.idx   "chave<TAB>desloc,tam[;desloc,tam...]" por linha, em ordem de bytes (LC_ALL=C sort). A chave é a palavra
             (ou uma forma dela, as linhas "&") em minúsculas, sem pontuação nas pontas. Os verbetes da chave vêm do
             maior para o menor, e o verbete exato (mesma grafia) vale o triplo: "ran" abre em "run", "foi" em "ser".
  LANG.fold  o mesmo, só para as chaves que mudam sem acento (chave sem acento -> verbetes).

Ficam de fora as expressões (verbete com espaço) e os afixos ("-ismo", "re-"). Na pronúncia fica só a parte BR
(português) ou US (inglês) quando houver. --max-acepcoes N corta as acepções além da N-ésima em cada classe (para
caber no cartão; 0 = sem corte).

Dados: reader.dict (https://reader-dict.com), da Wiktionary, licença CC BY-SA 4.0.
"""
import bz2
import html.parser
import re
import sys
import unicodedata

SKIP_TAGS = {"svg", "table", "math", "style", "script"}
VOID_TAGS = {"br", "img", "hr", "wbr", "input", "meta", "link", "use", "path", "rect"}
ROMAN = ["i", "ii", "iii", "iv", "v", "vi", "vii", "viii", "ix", "x", "xi", "xii", "xiii", "xiv", "xv"]


def clean(text):
    text = text.replace("\xa0", " ")
    text = re.sub(r"\s*<>", "", text)  # predefinição vazia da Wiktionary
    text = re.sub(r"\s+", " ", text)
    text = re.sub(r"\s*\(\s*\)(?=\s*[,.;:])", "", text)  # fórmula removida dentro de parênteses
    text = re.sub(r"\s*\(\s*\)", "", text)
    return text.strip()


def marker(depth, n):
    if depth <= 1:
        return "%d." % n
    if depth == 2:
        return (chr(ord("a") + n - 1) if n <= 26 else str(n)) + "."
    return (ROMAN[n - 1] if n <= len(ROMAN) else str(n)) + "."


class Definition(html.parser.HTMLParser):
    """Transforma o HTML de um verbete em linhas: "# Classe" e as acepções numeradas por nível."""

    def __init__(self, max_senses=0):
        super().__init__(convert_charrefs=True)
        self.max_senses = max_senses

    def run(self, data):
        self.reset()
        self.lines = []
        self.skip = 0
        self.in_p = False
        self.p_text = []
        self.counters = []  # contador de acepções por nível de <ol>
        self.li_text = None  # texto da acepção aberta
        self.li_depth = 0
        self.top_count = 0
        self.feed(data)
        self.close()
        self.flush_li()
        while self.lines and self.lines[-1] == "":
            self.lines.pop()
        return self.lines

    def flush_li(self):
        if self.li_text is None:
            return
        text = clean("".join(self.li_text))
        self.li_text = None
        if not text or not self.counters:
            return
        depth = self.li_depth
        if self.max_senses and self.top_count > self.max_senses:
            return  # acepção (ou subacepção dela) além do corte
        n = self.counters[depth - 1]
        self.lines.append("   " * (min(depth, 3) - 1) + marker(depth, n) + " " + text)

    def handle_starttag(self, tag, attrs):
        if tag in SKIP_TAGS:
            if tag not in VOID_TAGS:
                self.skip += 1
            return
        if self.skip:
            return
        if tag == "p":
            self.flush_li()
            self.in_p = True
            self.p_text = []
        elif tag == "ol":
            self.flush_li()  # acepção com subacepções: a linha dela sai antes das filhas
            self.counters.append(0)
            if len(self.counters) == 1:
                self.top_count = 0
        elif tag == "li":
            self.flush_li()
            if not self.counters:
                self.counters.append(0)
            self.counters[-1] += 1
            if len(self.counters) == 1:
                self.top_count = self.counters[0]
            self.li_text = []
            self.li_depth = len(self.counters)

    def handle_endtag(self, tag):
        if tag in SKIP_TAGS:
            if self.skip:
                self.skip -= 1
            return
        if self.skip:
            return
        if tag == "p" and self.in_p:
            self.in_p = False
            title = clean("".join(self.p_text))
            if title:
                if self.lines:
                    self.lines.append("")
                self.lines.append("# " + title)
        elif tag == "li":
            self.flush_li()
        elif tag == "ol":
            self.flush_li()
            if self.counters:
                self.counters.pop()

    def handle_data(self, data):
        if self.skip:
            return
        if self.in_p:
            self.p_text.append(data)
        elif self.li_text is not None:
            self.li_text.append(data)


def pronunciation(raw, lang):
    raw = raw.strip()
    want = {"pt": "BR", "en": "US"}.get(lang)
    if want:
        for part in raw.split("·"):
            m = re.match(r"\s*" + want + r":\s*(.+)", part)
            if m:
                return m.group(1).strip()
    return raw


PUNCT_EDGES = " \t.,;:!?¡¿\"'«»“”‘’()[]{}…"


def key_of(word):
    """Chave do índice, ou None para o que não entra (expressões, afixos, vazio)."""
    word = word.strip()
    if not word or " " in word or "\t" in word:
        return None
    if word.startswith("-") or word.endswith("-"):
        return None
    k = word.lower().strip(PUNCT_EDGES)
    if not k or " " in k:
        return None
    return k


def fold(key):
    return "".join(c for c in unicodedata.normalize("NFD", key) if not unicodedata.combining(c))


def entries(path):
    opener = bz2.open if path.endswith(".bz2") else open
    with opener(path, "rt", encoding="utf-8", errors="replace") as f:
        head, pron, forms = None, None, []
        for line in f:
            line = line.rstrip("\n")
            if line.startswith("@ "):
                head, pron, forms = line[2:].strip(), None, []
            elif head is None:
                continue
            elif line.startswith(": "):
                if pron is None:
                    pron = line[2:]
            elif line.startswith("& "):
                forms.append(line[2:].strip())
            elif line.startswith("<html>"):
                yield head, pron, forms, line[len("<html>"):]
                head = None


def convert(src, lang, outdir, max_senses=0):
    parser = Definition(max_senses)
    exact, as_form, same_case = {}, {}, set()
    count = 0
    with open("%s/%s.dat" % (outdir, lang), "wb") as dat:
        off = 0
        for head, pron, forms, body in entries(src):
            hk = key_of(head)
            if hk is None:
                continue
            lines = parser.run(body)
            if not lines:
                continue
            text = head + "\n"
            if pron:
                p = pronunciation(pron, lang)
                if p:
                    text += "~ " + p + "\n"
            text += "\n".join(lines) + "\n"
            data = text.encode("utf-8")
            dat.write(data)
            pair = (off, len(data))
            off += len(data)
            count += 1
            exact.setdefault(hk, []).append(pair)
            if head == hk:
                same_case.add(pair)
            seen = {hk}
            for form in forms:
                fk = key_of(form)
                if fk and fk not in seen:
                    seen.add(fk)
                    as_form.setdefault(fk, []).append(pair)

    def merged(key):
        out = []
        for pair in exact.get(key, []) + as_form.get(key, []):
            if pair not in out:
                out.append(pair)
        # o verbete maior costuma ser a palavra comum; o exato (mesma grafia) vale o triplo. Empate: ordem do arquivo.
        def score(pair):
            return pair[1] * (3 if pair in same_case and pair in exact.get(key, []) else 1)
        return sorted(out, key=lambda p: -score(p))

    keys = set(exact) | set(as_form)
    index = {k: merged(k) for k in keys}
    folded = {}
    for k in sorted(keys, key=lambda s: s.encode("utf-8")):
        fk = fold(k)
        if fk == k:
            continue
        lst = folded.setdefault(fk, [])
        for pair in index[k]:
            if pair not in lst:
                lst.append(pair)

    def write(path, table):
        with open(path, "wb") as f:
            for k in sorted(table, key=lambda s: s.encode("utf-8")):
                pairs = ";".join("%d,%d" % p for p in table[k])
                f.write((k + "\t" + pairs + "\n").encode("utf-8"))

    write("%s/%s.idx" % (outdir, lang), index)
    write("%s/%s.fold" % (outdir, lang), folded)
    print("%s: %d verbetes, %d chaves" % (lang, count, len(index)))


def main(argv):
    args = [a for a in argv if not a.startswith("--")]
    max_senses = 0
    for i, a in enumerate(argv):
        if a == "--max-acepcoes" and i + 1 < len(argv):
            max_senses = int(argv[i + 1])
            args.remove(argv[i + 1])
        elif a in ("-h", "--help"):
            print(__doc__)
            return 0
    if len(args) != 3:
        print(__doc__, file=sys.stderr)
        return 2
    src, lang, outdir = args
    convert(src, lang, outdir, max_senses)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
