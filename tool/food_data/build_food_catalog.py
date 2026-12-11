#!/usr/bin/env python3
"""Gera assets/data/food_catalog.json a partir da TACO (4a edicao, 2011).

Uso (na raiz do projeto):
    python3 tool/food_data/build_food_catalog.py

Etapas:
1. Le os CSVs normalizados da TACO em tool/food_data/raw/.
2. Cria nomes amigaveis de busca (display_name) mantendo o nome tecnico.
3. Adiciona palavras-chave regionais (aipim/macaxeira, cacetinho/pao de sal...).
4. Associa medidas caseiras APROXIMADAS (colher, concha, fatia, unidade...).
5. Acrescenta preparacoes NutriHub derivadas da propria TACO (ex.: arroz com feijao).

Nao ha dependencias alem da biblioteca padrao do Python.
"""

from __future__ import annotations

import csv
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
RAW = ROOT / "tool" / "food_data" / "raw"
OUTPUT = ROOT / "assets" / "data" / "food_catalog.json"

# Incrementar sempre que o conteudo gerado mudar: o app reimporta o catalogo.
CATALOG_VERSION = "taco4-2011+nh3"

CITATION = (
    "TACO - Tabela Brasileira de Composição de Alimentos, 4ª edição revisada e "
    "ampliada. NEPA/UNICAMP, Campinas, 2011. Planilhas normalizadas pelo projeto "
    "taco-api (MIT). Leites fluidos: USDA FoodData Central (SR Legacy)."
)

# Itens TACO sem nenhum valor de macro ("*" = amostras em reavaliacao na 4a ed.).
# Sal legitimamente nao tem energia (NA -> 0) e continua no catalogo.
MACRO_FIELDS = ("kcal", "protein", "carbohydrates", "lipids")

# ---------------------------------------------------------------------------
# Nomes amigaveis (id TACO -> nome de busca). Os demais usam a heuristica.
# ---------------------------------------------------------------------------
DISPLAY_OVERRIDES: dict[int, str] = {
    1: "Arroz integral cozido",
    3: "Arroz branco cozido",
    5: "Arroz branco tipo 2 cozido",
    7: "Aveia em flocos",
    40: "Macarrão cru",
    52: "Pão de forma integral",
    53: "Pão francês",
    54: "Pão sovado",
    63: "Torrada de pão francês",
    86: "Mandioquinha cozida",
    87: "Mandioquinha crua",
    88: "Batata-doce cozida",
    89: "Batata-doce crua",
    91: "Batata inglesa cozida",
    93: "Batata frita",
    121: "Farinha de mandioca crua",
    122: "Farinha de mandioca torrada",
    124: "Fécula de mandioca (goma)",
    129: "Mandioca cozida",
    130: "Mandioca crua",
    131: "Farofa de mandioca temperada",
    132: "Mandioca frita",
    140: "Pão de queijo assado",
    141: "Pão de queijo cru (massa)",
    167: "Açaí com xarope de guaraná (polpa)",
    168: "Açaí (polpa congelada)",
    175: "Banana da terra",
    178: "Banana maçã",
    179: "Banana nanica",
    180: "Banana ouro",
    182: "Banana prata",
    221: "Maçã argentina com casca",
    222: "Maçã fuji com casca",
    225: "Mamão formosa",
    226: "Mamão papaia",
    235: "Melancia",
    236: "Melão",
    239: "Morango",
    260: "Azeite de oliva extravirgem",
    261: "Manteiga com sal",
    262: "Manteiga sem sal",
    272: "Óleo de soja",
    276: "Abadejo grelhado (filé)",
    277: "Atum em óleo (conserva)",
    301: "Merluza assada (filé)",
    315: "Salmão grelhado com pele",
    317: "Salmão grelhado sem pele",
    319: "Sardinha em óleo (conserva)",
    326: "Carne moída (acém) cozida",
    327: "Carne moída (acém) crua",
    328: "Acém cozido sem gordura",
    344: "Contra-filé grelhado com gordura",
    346: "Contra-filé grelhado sem gordura",
    347: "Costela bovina assada",
    349: "Coxão duro cozido",
    351: "Coxão mole cozido",
    353: "Cupim assado",
    356: "Fígado bovino grelhado",
    358: "Filé mignon grelhado",
    361: "Fraldinha cozida",
    363: "Lagarto cozido",
    368: "Maminha grelhada",
    370: "Alcatra grelhada (miolo, sem gordura)",
    371: "Músculo cozido",
    377: "Patinho grelhado",
    381: "Picanha grelhada com gordura",
    383: "Picanha grelhada sem gordura",
    396: "Coxa de frango assada com pele",
    398: "Coxa de frango cozida sem pele",
    401: "Filé de frango à milanesa",
    406: "Peito de frango assado com pele",
    408: "Peito de frango cozido",
    409: "Peito de frango cru",
    410: "Peito de frango grelhado",
    413: "Sobrecoxa de frango assada sem pele",
    448: "Iogurte natural",
    449: "Iogurte natural desnatado",
    455: "Leite achocolatado",
    456: "Leite desnatado em pó",
    457: "Leite desnatado",
    458: "Leite integral",
    459: "Leite integral em pó",
    461: "Queijo minas frescal",
    462: "Queijo minas meia cura",
    463: "Queijo muçarela",
    464: "Queijo parmesão",
    467: "Queijo prato",
    468: "Requeijão cremoso",
    469: "Ricota",
    471: "Café coado",
    478: "Água de coco",
    480: "Refrigerante de cola",
    481: "Refrigerante de guaraná",
    485: "Ovo de codorna",
    486: "Clara de ovo cozida",
    487: "Gema de ovo cozida",
    488: "Ovo cozido",
    489: "Ovo cru",
    490: "Ovo frito",
    492: "Açúcar cristal",
    493: "Açúcar mascavo",
    494: "Açúcar refinado",
    507: "Mel",
    511: "Café em pó",
    533: "Cuscuz de milho cozido",
    551: "Tapioca com manteiga",
    557: "Amendoim cru",
    558: "Amendoim torrado salgado",
    575: "Grão-de-bico cru",
    577: "Lentilha cozida",
    582: "Bebida de soja",
    584: "Tofu",
    588: "Castanha de caju torrada",
    589: "Castanha-do-pará",
}

# ---------------------------------------------------------------------------
# Popularidade (prior de ranking da busca): 3 = basicos do dia a dia
# brasileiro, 2 = comuns, 1 = demais nomes curados acima, 0 = resto,
# -1 = versao crua quando existe versao preparada do mesmo alimento.
# ---------------------------------------------------------------------------
STAPLES: set[int] = {
    3, 53, 140, 182, 410, 471, 488, 490, 551, 533, 561, 168, 129, 91, 88,
    326, 222, 214, 463, 461, 7, 448, 494, 261, 157, 78,
}
COMMON: set[int] = {
    1, 52, 54, 63, 179, 178, 225, 226, 235, 236, 239, 567, 577, 377, 370,
    358, 383, 396, 408, 413, 317, 301, 489, 487, 486, 457, 459, 462, 464,
    467, 468, 469, 507, 492, 260, 272, 110, 109, 100, 115, 116, 152, 132,
    93, 140, 131, 122, 586, 558, 584, 582, 480, 481, 478, 540, 537, 538,
    539, 527, 526, 542, 549, 547, 545, 546, 555, 556, 530, 386, 56, 58,
    163, 164, 169, 207, 208, 216, 221, 228, 231, 232, 237, 251, 256,
}
COOKED_HINTS = ("cozid", "grelhad", "assad", "frit", "refogad")

# ---------------------------------------------------------------------------
# Palavras-chave regionais: todos os trechos (minusculos) precisam aparecer no
# nome tecnico TACO para acrescentar os termos.
# ---------------------------------------------------------------------------
KEYWORD_RULES: list[tuple[tuple[str, ...], str]] = [
    (("mandioca",), "aipim macaxeira"),
    (("farinha, de mandioca",), "farinha de pau farinha d'água"),
    (("fécula, de mandioca",), "goma tapioca polvilho"),
    (("pão, trigo, francês",), "cacetinho pão de sal carioquinha filão média"),
    (("batata, baroa",), "mandioquinha batata salsa"),
    (("abóbora",), "jerimum"),
    (("tangerina",), "mexerica bergamota"),
    (("mexerica",), "tangerina bergamota"),
    (("biscoito",), "bolacha"),
    (("refrigerante",), "refri"),
    (("frango",), "galinha"),
    (("salada, de legumes, cozida no vapor",), "legumes variados cozidos mix de legumes"),
    (("feijão, fradinho",), "feijão de corda"),
    (("macarrão",), "massa"),
    (("carne, bovina",), "boi carne vermelha"),
    (("acém, moído",), "carne moída"),
    (("porco",), "suíno"),
    (("mozarela",), "muçarela mussarela"),
    (("abacaxi",), "ananás"),
    (("café, infusão",), "cafezinho café preto"),
    (("frango, peito",), "filé de frango"),
    (("cuscuz, de milho",), "cuscuz nordestino flocão"),
    (("ovo, de galinha",), "ovo"),
    (("chá, mate",), "chimarrão"),
    (("cerveja",), "chopp"),
    (("aguardente",), "cachaça pinga"),
    (("castanha-do-brasil",), "castanha do pará"),
    (("soja, extrato solúvel",), "leite de soja"),
    (("açaí",), "açaí na tigela"),
    (("leite, de vaca",), "leite"),
    (("iogurte",), "yogurt"),
    (("batata, doce",), "batata-doce"),
    (("pão", "forma"), "pão de forma"),
]

# ---------------------------------------------------------------------------
# Medidas caseiras APROXIMADAS. Primeira regra que casar vence.
# (trechos obrigatorios, trechos proibidos, [(chave, rotulo, gramas)])
# ---------------------------------------------------------------------------
Portion = tuple[str, str, float]

CUP = ("copo_americano", "copo americano (190 ml)", 190.0)
MUG = ("xicara_cha", "xícara de chá (240 ml)", 240.0)
CAN = ("lata", "lata (350 ml)", 350.0)

PORTION_RULES: list[tuple[tuple[str, ...], tuple[str, ...], list[Portion]]] = [
    (("arroz", "cozido"), (), [
        ("colher_sopa", "colher de sopa cheia", 25.0),
        ("colher_servir", "colher de servir", 45.0),
        ("escumadeira", "escumadeira média", 90.0),
    ]),
    (("arroz carreteiro",), (), [("colher_servir", "colher de servir", 45.0)]),
    (("baião de dois",), (), [("colher_servir", "colher de servir", 45.0)]),
    (("feijão", "cozido"), (), [
        ("concha", "concha média", 86.0),
        ("colher_sopa", "colher de sopa cheia", 20.0),
    ]),
    (("lentilha", "cozida"), (), [
        ("concha", "concha média", 86.0),
        ("colher_sopa", "colher de sopa cheia", 20.0),
    ]),
    (("pão, trigo, francês",), (), [("unidade", "unidade (pão francês)", 50.0)]),
    (("pão", "forma"), (), [("fatia", "fatia", 25.0)]),
    (("pão, de queijo, assado",), (), [
        ("unidade_p", "unidade pequena", 10.0),
        ("unidade_m", "unidade média", 25.0),
        ("unidade_g", "unidade grande", 50.0),
    ]),
    (("ovo, de galinha, inteiro",), (), [("unidade", "unidade", 50.0)]),
    (("ovo, de galinha, clara",), (), [("unidade", "unidade (clara)", 30.0)]),
    (("ovo, de galinha, gema",), (), [("unidade", "unidade (gema)", 17.0)]),
    (("ovo, de codorna",), (), [("unidade", "unidade", 10.0)]),
    (("banana, prata",), (), [("unidade", "unidade média", 70.0)]),
    (("banana, nanica",), (), [("unidade", "unidade média", 100.0)]),
    (("banana, maçã",), (), [("unidade", "unidade média", 65.0)]),
    (("banana, da terra",), (), [("unidade", "unidade média", 150.0)]),
    (("banana, ouro",), (), [("unidade", "unidade média", 40.0)]),
    (("maçã", "crua"), (), [("unidade", "unidade média", 130.0)]),
    (("laranja", "crua"), (), [("unidade", "unidade média", 150.0)]),
    (("tangerina", "crua"), (), [("unidade", "unidade média", 120.0)]),
    (("mexerica", "crua"), (), [("unidade", "unidade média", 120.0)]),
    (("mamão, papaia",), (), [("meia_unidade", "meia unidade", 155.0)]),
    (("mamão, formosa",), (), [("fatia", "fatia média", 170.0)]),
    (("melancia",), (), [("fatia", "fatia média", 200.0)]),
    (("melão",), (), [("fatia", "fatia média", 115.0)]),
    (("morango",), (), [("unidade", "unidade", 12.0)]),
    (("polpa, congelada",), (), [("pacote", "pacote de polpa", 100.0)]),
    (("suco",), (), [CUP, ("copo_grande", "copo grande (300 ml)", 300.0)]),
    (("iogurte",), (), [("pote", "pote", 170.0)]),
    (("leite, fermentado",), (), [("frasco", "frasco", 80.0)]),
    (("leite", "pó"), (), [("colher_sopa", "colher de sopa", 15.0)]),
    (("achocolatado, pó",), (), [("colher_sopa", "colher de sopa", 15.0)]),
    (("capuccino, pó",), (), [("colher_sopa", "colher de sopa", 15.0)]),
    (("leite, de vaca",), (), [CUP, MUG]),
    (("leite, de cabra",), (), [CUP, MUG]),
    (("extrato solúvel, natural, fluido",), (), [CUP, MUG]),
    (("bebida láctea",), (), [CUP]),
    (("café, infusão",), (), [
        ("xicara_cafe", "xícara de café (50 ml)", 50.0),
        ("caneca", "caneca (240 ml)", 240.0),
    ]),
    (("chá,",), (), [MUG]),
    (("refrigerante",), (), [CUP, CAN]),
    (("cerveja",), (), [CUP, CAN]),
    (("bebida isotônica",), (), [("garrafa", "garrafa (500 ml)", 500.0)]),
    (("coco, água de",), (), [CUP]),
    (("cana, caldo de",), (), [CUP]),
    (("aguardente",), (), [("dose", "dose (50 ml)", 50.0)]),
    (("queijo, parmesão",), (), [("colher_sopa", "colher de sopa (ralado)", 10.0)]),
    (("requeijão",), (), [("colher_sopa", "colher de sopa", 20.0)]),
    (("queijo, mozarela",), (), [("fatia", "fatia", 20.0)]),
    (("queijo, prato",), (), [("fatia", "fatia", 20.0)]),
    (("queijo, minas",), (), [("fatia", "fatia", 30.0)]),
    (("manteiga",), (), [
        ("colher_cha", "colher de chá", 5.0),
        ("colher_sopa", "colher de sopa", 15.0),
    ]),
    (("margarina",), (), [
        ("colher_cha", "colher de chá", 5.0),
        ("colher_sopa", "colher de sopa", 15.0),
    ]),
    (("óleo",), (), [("colher_sopa", "colher de sopa", 8.0)]),
    (("azeite",), (), [("colher_sopa", "colher de sopa", 8.0)]),
    (("açúcar",), (), [
        ("colher_cha", "colher de chá", 5.0),
        ("colher_sopa", "colher de sopa", 12.0),
    ]),
    (("mel, de abelha",), (), [("colher_sopa", "colher de sopa", 20.0)]),
    (("aveia",), (), [("colher_sopa", "colher de sopa", 15.0)]),
    (("farofa",), (), [("colher_sopa", "colher de sopa", 15.0)]),
    (("farinha",), (), [("colher_sopa", "colher de sopa", 15.0)]),
    (("fécula",), (), [("colher_sopa", "colher de sopa", 15.0)]),
    (("polvilho, doce",), (), [("colher_sopa", "colher de sopa", 15.0)]),
    (("acém, moído",), ("cru",), [("colher_sopa", "colher de sopa cheia", 25.0)]),
    (("hambúrguer",), (), [("unidade", "unidade", 90.0)]),
    (("lingüiça",), (), [("gomo", "gomo", 50.0)]),
    (("presunto",), (), [("fatia", "fatia", 15.0)]),
    (("apresuntado",), (), [("fatia", "fatia", 15.0)]),
    (("mortadela",), (), [("fatia", "fatia", 15.0)]),
    (("salame",), (), [("fatia", "fatia", 5.0)]),
    (("frango, peito",), ("cru",), [("file", "filé médio", 100.0)]),
    (("carne, bovina",), ("cru", "crua", "moído", "almôndegas", "charque", "seca"), [
        ("bife", "bife médio", 100.0),
    ]),
    (("filé",), ("cru",), [("file", "filé médio", 120.0)]),
    (("atum, conserva",), (), [("lata", "lata drenada", 120.0)]),
    (("tapioca",), (), [("unidade", "unidade média", 80.0)]),
    (("cuscuz, de milho",), (), [("pedaco", "pedaço médio", 100.0)]),
    (("batata, inglesa, cozida",), (), [("unidade", "unidade média", 130.0)]),
    (("tomate, com semente",), (), [
        ("unidade", "unidade média", 100.0),
        ("fatia", "fatia", 15.0),
    ]),
    (("alface",), (), [("folha", "folha média", 10.0)]),
    (("cenoura, crua",), (), [("unidade", "unidade média", 100.0)]),
    (("biscoito, salgado, cream cracker",), (), [("unidade", "unidade", 7.0)]),
    (("biscoito, doce, maisena",), (), [("unidade", "unidade", 5.0)]),
    (("biscoito, doce, recheado",), (), [("unidade", "unidade", 13.0)]),
]

LIQUID_HINTS = (
    "suco", "leite, de vaca", "leite, de cabra", "extrato solúvel, natural, fluido",
    "bebida", "café, infusão", "chá,", "refrigerante", "cerveja", "coco, água de",
    "cana, caldo de", "aguardente",
)
LIQUID_EXCLUDES = ("pó",)

MICRONUTRIENT_FIELDS = {
    "cholesterol": "cholesterol_mg",
    "calcium": "calcium_mg",
    "magnesium": "magnesium_mg",
    "manganese": "manganese_mg",
    "phosphorus": "phosphorus_mg",
    "iron": "iron_mg",
    "potassium": "potassium_mg",
    "copper": "copper_mg",
    "zinc": "zinc_mg",
    "retinol": "retinol_mcg",
    "rae": "rae_mcg",
    "thiamin": "thiamin_mg",
    "riboflavin": "riboflavin_mg",
    "pyridoxine": "pyridoxine_mg",
    "niacin": "niacin_mg",
    "vitaminC": "vitamin_c_mg",
}


def to_float(raw: str | None) -> float | None:
    if raw is None:
        return None
    value = raw.strip()
    if not value:
        return None
    return float(value)


def clean_name(raw: str) -> str:
    return re.sub(r"\s+", " ", raw.replace(", ", ",").replace(",", ", ")).strip()


def heuristic_display(name: str) -> str:
    parts = [p.strip() for p in name.split(",") if p.strip()]
    if not parts:
        return name
    suco_index = next(
        (i for i, p in enumerate(parts) if i > 0 and p.lower().startswith("suco")),
        None,
    )
    if suco_index is not None:
        base = parts[0].lower()
        rest = [p for i, p in enumerate(parts[1:], start=1) if i != suco_index]
        label = parts[suco_index]
        return " ".join([label[0].upper() + label[1:], "de", base, *rest]).strip()
    return " ".join(parts)


def matches(name: str, required: tuple[str, ...], forbidden: tuple[str, ...]) -> bool:
    lower = name.lower()
    if not all(token in lower for token in required):
        return False
    words = set(re.split(r"[,\s]+", lower))
    return not any(f in words for f in forbidden)


def portions_for(name: str) -> list[dict]:
    portions: list[dict] = [
        {"key": "grama", "label": "grama", "grams": 1.0, "default": True},
    ]
    for required, forbidden, rule_portions in PORTION_RULES:
        if matches(name, required, forbidden):
            for key, label, grams in rule_portions:
                portions.append(
                    {"key": key, "label": label, "grams": grams, "default": False}
                )
            break
    return portions


def is_liquid(name: str) -> bool:
    lower = name.lower()
    words = set(re.split(r"[,\s]+", lower))
    has_hint = any(hint in lower for hint in LIQUID_HINTS)
    return has_hint and not any(ex in words for ex in LIQUID_EXCLUDES)


def keywords_for(name: str) -> str:
    lower = name.lower()
    extra: list[str] = []
    for required, words in KEYWORD_RULES:
        if all(token in lower for token in required):
            extra.append(words)
    return " ".join(dict.fromkeys(" ".join(extra).split()))


def round2(value: float | None) -> float | None:
    return None if value is None else round(value, 2)


def build() -> dict:
    categories = {
        int(row["id"]): row["name"]
        for row in csv.DictReader(open(RAW / "taco_categories.csv", encoding="utf-8"))
    }
    nutrients = {
        int(row["foodId"]): row
        for row in csv.DictReader(open(RAW / "taco_nutrients.csv", encoding="utf-8"))
    }

    foods: list[dict] = []
    by_taco_id: dict[int, dict] = {}
    for row in csv.DictReader(open(RAW / "taco_food.csv", encoding="utf-8")):
        taco_id = int(row["id"])
        name = clean_name(row["name"])
        n = nutrients[taco_id]
        if all(to_float(n[f]) is None for f in MACRO_FIELDS) and not name.startswith(
            "Sal,"
        ):
            continue
        micronutrients = {
            target: round2(to_float(n.get(source)))
            for source, target in MICRONUTRIENT_FIELDS.items()
            if to_float(n.get(source)) is not None
        }
        liquid = is_liquid(name)
        portions = portions_for(name)
        if liquid:
            portions.insert(
                1, {"key": "ml", "label": "ml (≈ 1 g)", "grams": 1.0, "default": False}
            )
        food = {
            "id": f"taco-{taco_id}",
            "source": "taco",
            "name": name,
            "display_name": DISPLAY_OVERRIDES.get(taco_id, heuristic_display(name)),
            "category": categories[int(row["categoryId"])],
            "kcal": round2(to_float(n["kcal"]) or 0.0),
            "protein_g": round2(to_float(n["protein"]) or 0.0),
            "carbs_g": round2(to_float(n["carbohydrates"]) or 0.0),
            "fat_g": round2(to_float(n["lipids"]) or 0.0),
            "fiber_g": round2(to_float(n["dietaryFiber"]) or 0.0),
            "sodium_mg": round2(to_float(n["sodium"])),
            "micronutrients": micronutrients,
            "keywords": keywords_for(name),
            "is_liquid": liquid,
            "portions": portions,
        }
        food["popularity"] = (
            3 if taco_id in STAPLES
            else 2 if taco_id in COMMON
            else 1 if taco_id in DISPLAY_OVERRIDES
            else 0
        )
        foods.append(food)
        by_taco_id[taco_id] = food

    apply_raw_penalty(foods)

    foods.extend(nutrihub_preparations(by_taco_id))
    foods.extend(usda_references())
    return {
        "version": CATALOG_VERSION,
        "citation": CITATION,
        "foods": foods,
    }


def base_key(name: str) -> str:
    parts = [p.strip().lower() for p in name.split(",")]
    kept = [
        p for p in parts
        if p not in ("cru", "crua", "cruas", "crus")
        and not any(p.startswith(h) for h in COOKED_HINTS)
    ]
    return ",".join(kept)


def apply_raw_penalty(foods: list[dict]) -> None:
    """Cru perde para cozido/grelhado quando ambos existem (arroz, feijao...)."""
    prepared = {
        base_key(f["name"])
        for f in foods
        if any(h in f["name"].lower() for h in COOKED_HINTS)
    }
    for food in foods:
        words = {p.strip().lower() for p in food["name"].split(",")}
        is_raw = bool(words & {"cru", "crua", "cruas", "crus"})
        if is_raw and base_key(food["name"]) in prepared and food["popularity"] <= 0:
            food["popularity"] = -1


def blend(parts: list[tuple[dict, float]]) -> dict:
    """Media ponderada por 100 g de alimentos TACO (frações somam 1)."""
    keys = ("kcal", "protein_g", "carbs_g", "fat_g", "fiber_g", "sodium_mg")
    result = {}
    for key in keys:
        result[key] = round2(sum((food[key] or 0.0) * share for food, share in parts))
    return result


def nutrihub_preparations(by_taco_id: dict[int, dict]) -> list[dict]:
    arroz = by_taco_id[3]
    feijao = by_taco_id[561]
    values = blend([(arroz, 0.6), (feijao, 0.4)])
    return [
        {
            "id": "nh-arroz-com-feijao",
            "source": "nutrihub",
            "name": "Arroz com feijão (60% arroz branco + 40% feijão carioca)",
            "display_name": "Arroz com feijão",
            "category": "Alimentos preparados",
            **values,
            "micronutrients": {},
            "keywords": "prato feito pf",
            "popularity": 2,
            "is_liquid": False,
            "portions": [
                {"key": "grama", "label": "grama", "grams": 1.0, "default": True},
                {"key": "colher_servir", "label": "colher de servir", "grams": 45.0,
                 "default": False},
                {"key": "porcao", "label": "porção média (prato)", "grams": 150.0,
                 "default": False},
            ],
        }
    ]


def usda_references() -> list[dict]:
    """Leites fluidos que a TACO 4a ed. deixou sem dados (em reavaliacao).

    Valores por 100 g do USDA FoodData Central, SR Legacy:
    01077 (Milk, whole, 3.25% milkfat) e 01085 (Milk, nonfat).
    """
    milk_portions = [
        {"key": "grama", "label": "grama", "grams": 1.0, "default": True},
        {"key": "ml", "label": "ml (≈ 1 g)", "grams": 1.0, "default": False},
        {"key": CUP[0], "label": CUP[1], "grams": CUP[2], "default": False},
        {"key": MUG[0], "label": MUG[1], "grams": MUG[2], "default": False},
    ]
    return [
        {
            "id": "usda-01077",
            "source": "usda",
            "name": "Leite, de vaca, integral, fluido (USDA 01077)",
            "display_name": "Leite integral",
            "category": "Leite e derivados",
            "kcal": 61.0,
            "protein_g": 3.15,
            "carbs_g": 4.8,
            "fat_g": 3.25,
            "fiber_g": 0.0,
            "sodium_mg": 43.0,
            "micronutrients": {"calcium_mg": 113.0, "cholesterol_mg": 10.0},
            "keywords": "leite de vaca leite inteiro",
            "popularity": 3,
            "is_liquid": True,
            "portions": milk_portions,
        },
        {
            "id": "usda-01085",
            "source": "usda",
            "name": "Leite, de vaca, desnatado, fluido (USDA 01085)",
            "display_name": "Leite desnatado",
            "category": "Leite e derivados",
            "kcal": 34.0,
            "protein_g": 3.37,
            "carbs_g": 4.96,
            "fat_g": 0.08,
            "fiber_g": 0.0,
            "sodium_mg": 42.0,
            "micronutrients": {"calcium_mg": 122.0, "cholesterol_mg": 2.0},
            "keywords": "leite de vaca leite magro",
            "popularity": 2,
            "is_liquid": True,
            "portions": milk_portions,
        },
    ]


def main() -> None:
    catalog = build()
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    OUTPUT.write_text(
        json.dumps(catalog, ensure_ascii=False, separators=(",", ":")),
        encoding="utf-8",
    )
    foods = catalog["foods"]
    with_portions = sum(1 for f in foods if len(f["portions"]) > 1)
    print(
        f"{len(foods)} alimentos gravados em {OUTPUT.relative_to(ROOT)} "
        f"({with_portions} com medidas caseiras, versão {catalog['version']})."
    )


if __name__ == "__main__":
    main()
