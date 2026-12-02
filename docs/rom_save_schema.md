# ROM Save Schema Reference (`baserom.gba` / `fomt_decomp`)

Referência exata das estruturas persistidas em SRAM pela ROM de *Harvest Moon: Friends of Mineral Town* (`func_08011650`, bloco total de `0x34F4` bytes por slot, com stride `0x3FEC` entre slots).

## Mapa de Offsets do Bloco Salvo (`0x34F4` bytes)

| Offset (Save) | Offset (`GameData`) | Tamanho | Estrutura / Módulo ROM | Conteúdo Principal |
|---|---|---|---|---|
| `+0x0008` | `+0x0008` | `0x0C` | `GameDate` + `GameTime` | `year` (8-bit), `season` (2-bit: 0..3), `day` (5-bit), `clock_hour` (5-bit), `clock_minute` (6-bit) |
| `+0x0014` | `+0x0014` | `0x1A94` | `Farm` (`farm.hh`) | Nome da fazenda (`FixedStr<12>`), `lumber` (`unk_0010_0`, 10-bit, max `999`), `has_horse`, `Horse`, `ShippingBin`, `FarmHouse`, `Coop`, `Barn`, `Field` (`43x25` = `1075` células) |
| `+0x1AA8` | `+0x1AB8` | `0x130` | `func_0809AB8C` | `gold` (inicial `500`, max `999_999_999`), flags de marcos (`>= 99_999`, `>= 99_999_999`), histórico de ganhos (`30` entradas / `4` entradas), casas extras (`town_cottage`, `mountain_cottage`, `beach_cottage`) |
| `+0x1BD8` | `+0x1BE8` | `0x98` | `Farmer` (`farmer.hh`) | `name` (`FixedStr<12>`), `birthday` (`GameDate`), `location` (`ActorLocation`), `ToolLevel[6]`, `num_power_berries` (`0..10`), `ate_mysterious_berry`, `stamina` (`150` inicial), `fatigue` (`0..200` ROM / `0..100` UI), `step_count` (`0..1_000_000_000`), `HeldItem`, `ToolStack`, `Rucksack` |
| `+0x1C70` | `+0x1C80` | `0x30` | `Dog` (`dog.hh`, `pet.hh`) | `name`, `friendship`, `age`, `growth_stage` (`0..1`), `frisbee_record`, `frisbee_gauge_limit` |
| `+0x1CA0` | `+0x1CB0` | `0x2C` | `func_0800FF8C` | Clima atual / previsão e estado diário da cidade |
| `+0x1CCC` | `+0x1CDC` | `0x08` | `EntityLocation` | Localização auxiliar |
| `+0x1CD4` | `+0x1CE4` | `0x478` | `func_0809EEE8` | Todos os NPCs (`Npc`), 6 Bachelorettes (`Bachelorette`: Popuri, Elli, Karen, Ann, Mary, Harvest Goddess), 7 Harvest Sprites (`HarvestSprite`), estado de casamento e filho (`func_0809E9B8`) |
| `+0x214C` | `+0x2164` | `0x80` | `func_0809C6BC` | Flags de história, eventos únicos vistos, eventos de coração/rivais, tutoriais, festivais vencidos e contadores de progresso |
| `+0x2214` | `+0x222C` | `0xA07` | `func_0809A8AC` | Livro de receitas (`128` slots de `0x14` bytes via tabela `gUnk_0810110C`) |
| `+0x34C8` | `+0x34E0` | `0x10` | `func_080A1A48` | Estado diário de coletáveis/obstáculos externos |

---

## Índices de Ferramentas (`Farmer::ToolLevel[6]`, `farmer.cc`)

| Índice | Ferramenta Base | Níveis (`LEVEL_0` .. `LEVEL_5`) |
|---|---|---|
| `0` | `Iron Hoe` | Normal, Copper, Silver, Gold, Mystrile, Cursed/Blessed/Mythic |
| `1` | `Iron Sickle` | Normal, Copper, Silver, Gold, Mystrile, Cursed/Blessed/Mythic |
| `2` | `Iron Axe` | Normal, Copper, Silver, Gold, Mystrile, Cursed/Blessed/Mythic |
| `3` | `Iron Hammer` | Normal, Copper, Silver, Gold, Mystrile, Cursed/Blessed/Mythic |
| `4` | `Watering Can` | Normal, Copper, Silver, Gold, Mystrile, Cursed/Blessed/Mythic |
| `5` | `Fishing Rod` | Normal, Copper, Silver, Gold, Mystrile, Cursed/Blessed/Mythic |

---

## Upgrades da Casa (`FarmHouse`, `farm_house.hh`)

- `upgrade_level` (`0..2`)
- `window_style` (`0..3`), `mailbox_style` (`0..3`), `doghouse_style` (`0..3`)
- `has_bathroom`, `has_fridge`, `has_shelf`, `has_record_player`, `has_large_bed`, `has_carpet`, `has_vase` (`vase_article_id`, `vase_article_lifespan`), `has_mirror`, `has_clock`, `has_stocking` (`stocking_article_id`), `fireplace_lighted`
- `has_kitchen` + 8 utensílios: `knife`, `frying_pan`, `pot`, `mixer`, `whisk`, `rolling_pin`, `oven`, `seasoning_set`
- Contêineres: `Fridge` (`64` slots), `Shelf` (`64` slots), `ToolChest` (`64` slots), `RecordPlayer` (`has_album`, `album_id`)

---

## Regras Diárias de Relacionamento (`npc.cc`, `bachelorette.cc`, `harvest_sprite.cc`)

- **`Npc` (todos os 41 personagens)**:
  - `friendship` inicial = `50` (intervalo `0..255`).
  - Se não falou (`!spoken_today`) nem presenteou (`!gifted_today`): `days_since_last_spoken` sobe até `31` e `friendship` cai `1` ponto se `rand() % 100 < 10`.
- **`Bachelorette`**:
  - `love` inicial = `0` (intervalo `0..65535`).
  - Se `spoken_today`: `+200` love.
  - Se `days_since_last_spoken != 0` e `rand() % 100 < 10`: `-200` love.
  - Decaimento diário adicional se `decay_love` ativo (`-100` ou `-1000` após eventos > 5 se `days_since_last_spoken > 4` e `rand() % 100 < 10`).
  - `player_events` (`0..6`), `rival_events` (`0..5`), `days_since_player_event` (`0..7`), `days_since_rival_event` (`0..7`).
- **`HarvestSprite`**:
  - `task_exp[3]` (`0..255` para `harvest`, `water`, `animals`), `minigame_exp[3]` (`0..31`), `current_task` (`0..3`, `3 = TASK_NONE`), `work_days_left` (`0..7`), `played_minigame` (`bool`).
  - Quando `work_days_left > 0` em `TaskDayUpdate()`: `work_days_left -= 1`, se chegar a `0` volta a `TASK_NONE`, e `friendship -= 2`.
