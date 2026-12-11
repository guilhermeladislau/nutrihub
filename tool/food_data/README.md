# Dados de alimentos (Módulo 2)

Gera o catálogo offline `assets/data/food_catalog.json`, importado pelo app no SQLite
(Drift + FTS5) na primeira abertura e sempre que a `version` do arquivo mudar.

```bash
python3 tool/food_data/build_food_catalog.py
```

## Fontes

| Arquivo | Origem |
| :--- | :--- |
| `raw/taco_food.csv`, `raw/taco_nutrients.csv`, `raw/taco_categories.csv` | **TACO — Tabela Brasileira de Composição de Alimentos, 4ª edição revisada e ampliada** (NEPA/UNICAMP, 2011). A reprodução é permitida citando a fonte. CSVs normalizados pelo projeto [taco-api](https://github.com/raulfdm/taco-api) (MIT): `NA` e `*` viram vazio e `Tr` (traço) vira `0`. |
| Leite integral e desnatado | USDA FoodData Central, SR Legacy (`01077` e `01085`). Na TACO 4ª ed. esses itens estão sem dados (amostras em reavaliação). |

## O que o script faz

1. **Nomes amigáveis** (`display_name`), como "Peito de frango grelhado", mantendo o nome técnico da TACO (`name`) para a busca.
2. **Palavras-chave regionais**: aipim/macaxeira, cacetinho/pão de sal, jerimum, mexerica/bergamota, bolacha, entre outras.
3. **Medidas caseiras aproximadas**: colher de sopa, concha, fatia, unidade P/M/G, copo e outras. São referências populares, não medições: confira com a sua cozinha.
4. **Remove itens sem nenhum dado de macro**: iogurte sabor abacaxi, coco verde e os leites, que voltam pela fonte USDA. Óleos e sal permanecem, porque neles o vazio significa "não se aplica" (zero real).
5. **Preparações NutriHub** derivadas da própria TACO, por exemplo arroz com feijão = 60% arroz branco cozido + 40% feijão carioca cozido.

Ao mudar o conteúdo gerado, incremente `CATALOG_VERSION` no script.
