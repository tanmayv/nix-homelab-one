interface FoodEntry {
  id: string;
  name: string;       // canonical lowercase name — also used as a match target
  aliases: string[];  // all lowercase alternative names / spellings
  serving: string;    // what "1 unit" means (informational only)
  calories: number;
  protein: number;
  carbs: number;
  fiber: number;
  sugar: number;
}

// ── Values sourced from IFCT 2017 and USDA FDC for typical home-cooked portions ──

export const FOOD_DB: FoodEntry[] = [

  // ── Roti / Bread (per individual piece) ───────────────────────────────────
  // 1 chapati = ~40g whole-wheat atta, dry-roasted on tawa
  { id: "chapati", name: "chapati", aliases: ["roti", "phulka", "fulka", "wheat roti", "chapatis", "rotis", "chappati"], serving: "1 piece (~40g)", calories: 120, protein: 4, carbs: 23, fiber: 2, sugar: 0 },
  // 1 paratha = ~60g atta + 8ml oil on tawa
  { id: "paratha", name: "paratha", aliases: ["plain paratha", "lachha paratha", "laccha paratha", "parathas"], serving: "1 piece", calories: 210, protein: 5, carbs: 30, fiber: 2, sugar: 0 },
  { id: "aloo_paratha", name: "aloo paratha", aliases: ["potato paratha", "stuffed paratha", "alu paratha", "aloo parathas"], serving: "1 piece", calories: 260, protein: 5, carbs: 38, fiber: 3, sugar: 1 },
  { id: "gobi_paratha", name: "gobi paratha", aliases: ["cauliflower paratha", "gobi parathas"], serving: "1 piece", calories: 230, protein: 5, carbs: 34, fiber: 3, sugar: 1 },
  { id: "methi_paratha", name: "methi paratha", aliases: ["fenugreek paratha", "methi parathas"], serving: "1 piece", calories: 210, protein: 5, carbs: 28, fiber: 3, sugar: 0 },
  { id: "naan", name: "naan", aliases: ["butter naan", "tandoori naan"], serving: "1 piece (~90g)", calories: 280, protein: 7, carbs: 50, fiber: 2, sugar: 3 },
  // 1 puri = ~25-30g, deep-fried
  { id: "puri", name: "puri", aliases: ["poori", "puris", "pooris"], serving: "1 piece", calories: 120, protein: 2, carbs: 16, fiber: 1, sugar: 0 },
  { id: "bhatura", name: "bhatura", aliases: ["bhatoora", "bhaturas"], serving: "1 piece", calories: 300, protein: 7, carbs: 44, fiber: 2, sugar: 0 },
  // bread: 1 slice = 75 cal; "bread toast" or "toast" defaults to 2 slices
  { id: "bread_toast", name: "bread toast", aliases: ["toast", "white bread toast", "brown bread toast"], serving: "2 slices", calories: 150, protein: 5, carbs: 28, fiber: 2, sugar: 2 },
  { id: "bread_slice", name: "bread", aliases: ["white bread", "brown bread", "bread slice", "slice of bread"], serving: "1 slice", calories: 75, protein: 2, carbs: 14, fiber: 1, sugar: 1 },
  { id: "pav", name: "pav", aliases: ["dinner roll", "bread roll", "ladi pav"], serving: "1 piece", calories: 110, protein: 3, carbs: 20, fiber: 1, sugar: 2 },

  // ── Rice (per 1 cup cooked / 1 bowl) ──────────────────────────────────────
  // 1 cup cooked white rice ~180g = ~235 cal (USDA)
  { id: "plain_rice", name: "plain rice", aliases: ["steamed rice", "boiled rice", "white rice", "chawal", "cooked rice", "rice", "basmati rice"], serving: "1 cup cooked (180g)", calories: 235, protein: 4, carbs: 52, fiber: 0, sugar: 0 },
  { id: "jeera_rice", name: "jeera rice", aliases: ["cumin rice", "zeera rice"], serving: "1 cup", calories: 260, protein: 4, carbs: 52, fiber: 1, sugar: 0 },
  // 1 plate biryani (restaurant/home) ~280–320g
  { id: "biryani", name: "biryani", aliases: ["veg biryani", "vegetable biryani", "paneer biryani", "egg biryani", "hyderabadi biryani"], serving: "1 plate (~300g)", calories: 390, protein: 10, carbs: 62, fiber: 3, sugar: 2 },
  { id: "veg_pulao", name: "veg pulao", aliases: ["pulao", "pilaf", "veg pilaf", "vegetable pulao", "mixed rice"], serving: "1 cup", calories: 245, protein: 5, carbs: 44, fiber: 2, sugar: 2 },
  // khichdi = rice + moong dal cooked together
  { id: "khichdi", name: "khichdi", aliases: ["khichri", "dal khichdi", "moong khichdi", "masala khichdi"], serving: "1 bowl (~200g)", calories: 220, protein: 8, carbs: 38, fiber: 4, sugar: 1 },
  { id: "curd_rice", name: "curd rice", aliases: ["dahi rice", "thayir sadam", "mosaranna"], serving: "1 bowl", calories: 200, protein: 6, carbs: 36, fiber: 1, sugar: 4 },
  { id: "lemon_rice", name: "lemon rice", aliases: ["nimmakaya annam", "chitranna"], serving: "1 bowl", calories: 240, protein: 4, carbs: 46, fiber: 1, sugar: 0 },
  { id: "tomato_rice", name: "tomato rice", aliases: ["tomato bath", "tomato sadam"], serving: "1 bowl", calories: 235, protein: 4, carbs: 44, fiber: 2, sugar: 4 },
  { id: "pongal", name: "pongal", aliases: ["ven pongal", "kara pongal", "khara pongal"], serving: "1 bowl (~180g)", calories: 255, protein: 7, carbs: 42, fiber: 2, sugar: 0 },

  // ── Dal / Legumes (per 1 katori / bowl ~150 ml) ───────────────────────────
  // Cooked toor/arhar dal ~90 cal/100g; 150g with minimal oil = ~130 cal
  { id: "dal", name: "dal", aliases: ["daal", "lentil soup", "plain dal", "toor dal", "arhar dal", "masoor dal", "moong dal", "yellow dal"], serving: "1 bowl (~150ml)", calories: 130, protein: 8, carbs: 20, fiber: 5, sugar: 1 },
  { id: "dal_tadka", name: "dal tadka", aliases: ["tadka dal", "daal tadka", "dal fry"], serving: "1 bowl", calories: 160, protein: 9, carbs: 20, fiber: 5, sugar: 1 },
  { id: "dal_makhani", name: "dal makhani", aliases: ["makhani dal", "dal makhni", "black dal"], serving: "1 bowl", calories: 270, protein: 12, carbs: 30, fiber: 8, sugar: 2 },
  // Sambar: very dilute lentil-vegetable broth — ~75 cal per bowl
  { id: "sambar", name: "sambar", aliases: ["sambhar", "south indian sambar"], serving: "1 bowl (~150ml)", calories: 75, protein: 3, carbs: 12, fiber: 3, sugar: 3 },
  { id: "rasam", name: "rasam", aliases: ["pepper rasam", "tomato rasam", "charu"], serving: "1 bowl (~150ml)", calories: 45, protein: 1, carbs: 8, fiber: 1, sugar: 2 },
  { id: "rajma", name: "rajma", aliases: ["kidney bean curry", "rajma masala", "red bean curry"], serving: "1 bowl (~150g)", calories: 200, protein: 11, carbs: 34, fiber: 9, sugar: 2 },
  { id: "chole", name: "chole", aliases: ["chana masala", "chhole", "chickpea curry", "chana"], serving: "1 bowl (~150g)", calories: 240, protein: 13, carbs: 38, fiber: 10, sugar: 3 },
  { id: "moong_dal_chilla", name: "moong dal chilla", aliases: ["moong chilla", "dal chilla", "moong cheela", "dal cheela"], serving: "1 piece (~80g)", calories: 110, protein: 6, carbs: 15, fiber: 2, sugar: 1 },

  // ── Sabzi / Vegetables (per 1 bowl ~150g) ────────────────────────────────
  // Dry aloo sabzi: potato + spices + oil
  { id: "aloo_sabzi", name: "aloo sabzi", aliases: ["potato sabzi", "aloo fry", "jeera aloo", "dry aloo", "alu sabzi", "sookhi aloo"], serving: "1 bowl (~150g)", calories: 160, protein: 3, carbs: 26, fiber: 3, sugar: 2 },
  { id: "aloo_gobi", name: "aloo gobi", aliases: ["potato cauliflower", "alu gobi", "gobi aloo"], serving: "1 bowl", calories: 155, protein: 4, carbs: 22, fiber: 4, sugar: 3 },
  { id: "aloo_matar", name: "aloo matar", aliases: ["potato peas curry", "alu matar", "matar aloo", "aloo peas"], serving: "1 bowl", calories: 190, protein: 5, carbs: 28, fiber: 5, sugar: 3 },
  { id: "bhindi", name: "bhindi", aliases: ["okra", "lady finger", "bhindi fry", "bhindi masala", "okra fry", "lady's finger"], serving: "1 bowl (~100g)", calories: 110, protein: 2, carbs: 12, fiber: 3, sugar: 2 },
  { id: "baingan_bharta", name: "baingan bharta", aliases: ["eggplant bharta", "brinjal bharta", "baigan bharta", "smoked eggplant"], serving: "1 bowl", calories: 140, protein: 3, carbs: 16, fiber: 4, sugar: 4 },
  // Palak paneer: spinach + paneer (15% fat) — per IFCT ~140 cal/100g
  { id: "palak_paneer", name: "palak paneer", aliases: ["spinach paneer", "saag paneer", "spinach cottage cheese"], serving: "1 bowl (~170g)", calories: 240, protein: 12, carbs: 10, fiber: 3, sugar: 2 },
  // Rich restaurant-style paneer butter masala
  { id: "paneer_butter_masala", name: "paneer butter masala", aliases: ["butter paneer", "paneer makhani", "paneer in tomato gravy"], serving: "1 bowl (~170g)", calories: 310, protein: 13, carbs: 16, fiber: 2, sugar: 5 },
  { id: "matar_paneer", name: "matar paneer", aliases: ["peas paneer", "mutter paneer", "paneer matar"], serving: "1 bowl", calories: 265, protein: 13, carbs: 20, fiber: 5, sugar: 4 },
  { id: "paneer_bhurji", name: "paneer bhurji", aliases: ["scrambled paneer", "paneer scramble"], serving: "1 bowl", calories: 260, protein: 14, carbs: 8, fiber: 1, sugar: 2 },
  { id: "kadai_paneer", name: "kadai paneer", aliases: ["karahi paneer", "karahi paneer"], serving: "1 bowl", calories: 290, protein: 14, carbs: 12, fiber: 3, sugar: 4 },
  { id: "shahi_paneer", name: "shahi paneer", aliases: ["paneer butter masala shahi"], serving: "1 bowl", calories: 330, protein: 13, carbs: 16, fiber: 2, sugar: 6 },
  { id: "mixed_veg", name: "mixed vegetable", aliases: ["mix veg", "mixed veg", "sabzi", "sabji", "veg sabzi", "subzi", "vegetable curry", "veg curry"], serving: "1 bowl", calories: 150, protein: 4, carbs: 20, fiber: 5, sugar: 4 },
  { id: "gobi_sabzi", name: "gobi sabzi", aliases: ["cauliflower sabzi", "gobi masala", "cauliflower fry", "gobi dry"], serving: "1 bowl", calories: 135, protein: 4, carbs: 16, fiber: 4, sugar: 3 },
  { id: "methi_sabzi", name: "methi sabzi", aliases: ["fenugreek leaves sabzi", "methi aloo"], serving: "1 bowl", calories: 130, protein: 5, carbs: 14, fiber: 4, sugar: 1 },
  { id: "lauki_sabzi", name: "lauki sabzi", aliases: ["bottle gourd", "ghiya sabzi", "dudhi sabzi", "lauki"], serving: "1 bowl", calories: 90, protein: 2, carbs: 12, fiber: 2, sugar: 4 },
  { id: "karela", name: "karela", aliases: ["bitter gourd", "bitter melon", "karela sabzi", "bitter gourd fry"], serving: "1 bowl", calories: 100, protein: 2, carbs: 12, fiber: 3, sugar: 2 },

  // ── Eggs (per individual egg / per standard portion) ──────────────────────
  // USDA: 1 large boiled egg (50g) = 77 cal, 6.3g protein, 0.6g carbs, 5.3g fat
  { id: "boiled_egg", name: "boiled egg", aliases: ["hard boiled egg", "soft boiled egg", "egg", "eggs", "boiled eggs", "anda", "anda boiled", "ubla anda"], serving: "1 egg (50g)", calories: 77, protein: 6, carbs: 1, fiber: 0, sugar: 1 },
  { id: "fried_egg", name: "fried egg", aliases: ["sunny side up", "egg fry", "anda fry", "fried eggs"], serving: "1 egg", calories: 105, protein: 7, carbs: 0, fiber: 0, sugar: 0 },
  // Scrambled eggs / omelette = 2-egg standard portion
  { id: "scrambled_eggs", name: "scrambled eggs", aliases: ["scrambled egg", "eggs scrambled", "plain scrambled"], serving: "2 eggs", calories: 185, protein: 13, carbs: 2, fiber: 0, sugar: 2 },
  { id: "omelette", name: "omelette", aliases: ["omelet", "plain omelette", "egg omelette", "anda omelette", "plain omelet"], serving: "2 eggs", calories: 185, protein: 13, carbs: 2, fiber: 0, sugar: 1 },
  { id: "masala_omelette", name: "masala omelette", aliases: ["spicy omelette", "indian omelette", "masala omelet", "veggie omelette", "onion omelette"], serving: "2 eggs", calories: 210, protein: 13, carbs: 5, fiber: 1, sugar: 1 },
  // Egg bhurji = 2-egg standard portion with spices and oil
  { id: "egg_bhurji", name: "egg bhurji", aliases: ["anda bhurji", "egg burji", "spicy scrambled eggs", "masala scrambled", "bhurji"], serving: "2 eggs", calories: 200, protein: 13, carbs: 5, fiber: 1, sugar: 2 },
  // Egg curry = 2 eggs in onion-tomato gravy
  { id: "egg_curry", name: "egg curry", aliases: ["anda curry", "egg masala", "anda masala", "egg gravy", "anda gravy"], serving: "2 eggs with gravy", calories: 240, protein: 14, carbs: 8, fiber: 1, sugar: 3 },
  { id: "egg_rice", name: "egg rice", aliases: ["egg fried rice", "anda rice", "egg pulao"], serving: "1 bowl", calories: 340, protein: 13, carbs: 48, fiber: 1, sugar: 2 },
  { id: "egg_sandwich", name: "egg sandwich", aliases: ["egg toast", "egg bread sandwich"], serving: "2 bread slices + 2 eggs", calories: 330, protein: 18, carbs: 28, fiber: 2, sugar: 3 },
  { id: "bread_omelette", name: "bread omelette", aliases: ["omelette bread", "egg bread omelette", "bread and omelette"], serving: "2 bread + 2 eggs", calories: 360, protein: 18, carbs: 30, fiber: 2, sugar: 2 },

  // ── South Indian Breakfast (per individual piece) ─────────────────────────
  // IFCT: 1 idli ~50g = 58–65 cal
  { id: "idli", name: "idli", aliases: ["idly", "idlis", "plain idli", "rice idli"], serving: "1 piece (~50g)", calories: 65, protein: 2, carbs: 13, fiber: 1, sugar: 0 },
  // 1 medium plain dosa ~75g batter
  { id: "dosa", name: "dosa", aliases: ["plain dosa", "sada dosa", "dosas", "crispy dosa"], serving: "1 medium (~75g)", calories: 130, protein: 3, carbs: 27, fiber: 1, sugar: 0 },
  { id: "masala_dosa", name: "masala dosa", aliases: ["potato dosa", "stuffed dosa", "masala dose"], serving: "1 piece", calories: 240, protein: 6, carbs: 40, fiber: 3, sugar: 2 },
  { id: "uttapam", name: "uttapam", aliases: ["uthappam", "oothappam", "veg uttapam", "onion uttapam"], serving: "1 medium", calories: 195, protein: 5, carbs: 34, fiber: 2, sugar: 3 },
  // 1 medu vada = ~45-50g
  { id: "medu_vada", name: "medu vada", aliases: ["medhu vada", "urad vada", "vada", "vadas", "vadai", "medu vadai"], serving: "1 piece (~50g)", calories: 135, protein: 4, carbs: 15, fiber: 2, sugar: 1 },
  { id: "rava_idli", name: "rava idli", aliases: ["semolina idli", "sooji idli", "rava idly"], serving: "1 piece", calories: 90, protein: 2, carbs: 16, fiber: 1, sugar: 1 },
  { id: "appam", name: "appam", aliases: ["hoppers", "aapam", "palappam"], serving: "1 piece", calories: 95, protein: 2, carbs: 20, fiber: 1, sugar: 1 },

  // ── North Indian Breakfast (per bowl) ────────────────────────────────────
  // Poha: flattened rice + oil + spices; IFCT ~220 cal per 150g cooked
  { id: "poha", name: "poha", aliases: ["aloo poha", "batata poha", "flattened rice", "beaten rice", "kanda poha", "pohe"], serving: "1 bowl (~150g)", calories: 220, protein: 4, carbs: 40, fiber: 2, sugar: 2 },
  { id: "upma", name: "upma", aliases: ["rava upma", "sooji upma", "semolina upma", "vegetable upma", "upma bowl"], serving: "1 bowl (~150g)", calories: 190, protein: 5, carbs: 32, fiber: 3, sugar: 2 },
  { id: "rava_dosa", name: "rava dosa", aliases: ["sooji dosa", "semolina dosa", "instant dosa"], serving: "1 medium", calories: 195, protein: 4, carbs: 36, fiber: 1, sugar: 1 },

  // ── Common Combo Meals ─────────────────────────────────────────────────────
  { id: "dal_chawal", name: "dal chawal", aliases: ["dal rice", "lentils and rice", "daal chawal", "dal with rice"], serving: "1 bowl dal + 1 cup rice", calories: 365, protein: 12, carbs: 72, fiber: 5, sugar: 1 },
  { id: "rajma_chawal", name: "rajma chawal", aliases: ["rajma rice", "kidney beans rice", "rajma with rice"], serving: "1 bowl rajma + 1 cup rice", calories: 435, protein: 15, carbs: 86, fiber: 9, sugar: 2 },
  { id: "chole_chawal", name: "chole chawal", aliases: ["chana rice", "chole rice", "chickpea rice"], serving: "1 bowl chole + 1 cup rice", calories: 475, protein: 17, carbs: 90, fiber: 10, sugar: 3 },
  { id: "idli_sambar", name: "idli sambar", aliases: ["idly sambar", "idli with sambar", "idli sambhar"], serving: "2 idli + bowl sambar", calories: 205, protein: 7, carbs: 38, fiber: 5, sugar: 3 },
  { id: "dosa_sambar", name: "dosa sambar", aliases: ["dosa with sambar", "dosa sambhar"], serving: "1 dosa + bowl sambar", calories: 205, protein: 6, carbs: 39, fiber: 4, sugar: 3 },
  { id: "chole_bhature", name: "chole bhature", aliases: ["chhole bhature", "bhature chole", "chole puri"], serving: "1 bhatura + bowl chole", calories: 540, protein: 20, carbs: 82, fiber: 12, sugar: 3 },
  { id: "puri_sabzi", name: "puri sabzi", aliases: ["puri aloo", "aloo puri", "puri with sabzi", "puri bhaji"], serving: "2 puri + bowl sabzi", calories: 390, protein: 7, carbs: 52, fiber: 4, sugar: 2 },

  // ── Snacks / Street Food ───────────────────────────────────────────────────
  // 1 samosa ~100g = ~155-165 cal per IFCT
  { id: "samosa", name: "samosa", aliases: ["aloo samosa", "veg samosa", "samosas"], serving: "1 piece (~100g)", calories: 165, protein: 3, carbs: 22, fiber: 2, sugar: 1 },
  { id: "pakora", name: "pakora", aliases: ["pakoda", "bhajia", "bhajiya", "fritters", "onion pakora", "veg pakora", "pakoras", "pakodas"], serving: "4–5 pieces", calories: 240, protein: 5, carbs: 28, fiber: 3, sugar: 2 },
  { id: "dhokla", name: "dhokla", aliases: ["besan dhokla", "khaman dhokla", "khaman"], serving: "1 piece (~70g)", calories: 65, protein: 2, carbs: 12, fiber: 1, sugar: 2 },
  { id: "pani_puri", name: "pani puri", aliases: ["golgappa", "gol gappa", "puchka", "paani puri"], serving: "6 pieces", calories: 185, protein: 4, carbs: 34, fiber: 3, sugar: 3 },
  { id: "bhel_puri", name: "bhel puri", aliases: ["bhel", "bhelpuri"], serving: "1 plate", calories: 210, protein: 5, carbs: 38, fiber: 3, sugar: 4 },
  { id: "vada_pav", name: "vada pav", aliases: ["vada pao", "batata vada pav"], serving: "1 piece", calories: 320, protein: 7, carbs: 50, fiber: 4, sugar: 4 },
  { id: "pav_bhaji", name: "pav bhaji", aliases: ["pavbhaji"], serving: "2 pav + bhaji", calories: 420, protein: 10, carbs: 62, fiber: 6, sugar: 7 },
  { id: "aloo_tikki", name: "aloo tikki", aliases: ["potato tikki", "aloo patties", "tikki"], serving: "1 piece (~80g)", calories: 140, protein: 2, carbs: 22, fiber: 2, sugar: 2 },
  { id: "momos", name: "momos", aliases: ["dumpling", "veg momos", "steamed momos", "fried momos"], serving: "6 pieces", calories: 270, protein: 8, carbs: 38, fiber: 3, sugar: 2 },
  { id: "maggi", name: "maggi", aliases: ["instant noodles", "noodles", "maggi noodles", "masala noodles"], serving: "1 pack cooked", calories: 350, protein: 8, carbs: 50, fiber: 2, sugar: 3 },

  // ── Dairy ────────────────────────────────────────────────────────────────
  // IFCT: curd (whole milk) ~98 cal/100g
  { id: "curd", name: "curd", aliases: ["dahi", "yogurt", "yoghurt", "plain curd", "full fat curd", "homemade curd"], serving: "1 bowl (150g)", calories: 100, protein: 6, carbs: 8, fiber: 0, sugar: 8 },
  { id: "paneer", name: "paneer", aliases: ["cottage cheese", "raw paneer", "fresh paneer"], serving: "100g", calories: 265, protein: 18, carbs: 3, fiber: 0, sugar: 3 },
  // Whole milk ~65 cal/100ml; 200ml = 130 cal
  { id: "milk", name: "milk", aliases: ["whole milk", "glass of milk", "toned milk", "cow milk"], serving: "1 glass (200ml)", calories: 130, protein: 7, carbs: 10, fiber: 0, sugar: 10 },
  { id: "lassi", name: "lassi", aliases: ["sweet lassi", "mango lassi", "punjabi lassi"], serving: "1 glass (250ml)", calories: 180, protein: 6, carbs: 22, fiber: 0, sugar: 20 },
  { id: "chaas", name: "chaas", aliases: ["buttermilk", "masala chaas", "mattha", "chach"], serving: "1 glass (250ml)", calories: 55, protein: 3, carbs: 6, fiber: 0, sugar: 5 },
  { id: "raita", name: "raita", aliases: ["boondi raita", "cucumber raita", "veg raita", "onion raita"], serving: "1 bowl (150g)", calories: 110, protein: 5, carbs: 10, fiber: 1, sugar: 8 },

  // ── Oats / Cereal ─────────────────────────────────────────────────────────
  // 40g dry oats (150 cal) + 200ml milk (130 cal) = ~280 cal; with water ~150 cal
  { id: "oats", name: "oats", aliases: ["oatmeal", "porridge", "oats porridge", "oat porridge", "rolled oats", "oat"], serving: "1 bowl cooked (40g dry)", calories: 165, protein: 6, carbs: 28, fiber: 4, sugar: 1 },
  { id: "muesli", name: "muesli", aliases: ["muesli with milk", "granola"], serving: "1 bowl with milk (45g dry + 150ml milk)", calories: 280, protein: 9, carbs: 48, fiber: 4, sugar: 14 },
  { id: "cornflakes", name: "cornflakes", aliases: ["corn flakes", "cornflakes with milk", "corn flakes with milk"], serving: "1 bowl with milk (30g + 150ml milk)", calories: 195, protein: 6, carbs: 38, fiber: 1, sugar: 11 },

  // ── Fruits ────────────────────────────────────────────────────────────────
  { id: "banana", name: "banana", aliases: ["kela", "bananas"], serving: "1 medium (100g)", calories: 90, protein: 1, carbs: 23, fiber: 3, sugar: 12 },
  { id: "apple", name: "apple", aliases: ["seb", "apples"], serving: "1 medium (150g)", calories: 80, protein: 0, carbs: 21, fiber: 3, sugar: 16 },
  { id: "orange", name: "orange", aliases: ["santra", "narangi", "oranges"], serving: "1 medium (130g)", calories: 60, protein: 1, carbs: 15, fiber: 3, sugar: 12 },
  { id: "mango", name: "mango", aliases: ["aam", "alphonso", "keri", "mangoes"], serving: "1 medium (200g)", calories: 130, protein: 1, carbs: 34, fiber: 4, sugar: 30 },
  { id: "papaya", name: "papaya", aliases: ["papita", "papayas"], serving: "1 cup diced (150g)", calories: 60, protein: 1, carbs: 15, fiber: 2, sugar: 8 },
  { id: "watermelon", name: "watermelon", aliases: ["tarbuz", "tarbooz"], serving: "2 cups (300g)", calories: 90, protein: 2, carbs: 22, fiber: 1, sugar: 18 },
  { id: "grapes", name: "grapes", aliases: ["angoor", "grape"], serving: "1 cup (150g)", calories: 100, protein: 1, carbs: 27, fiber: 1, sugar: 23 },
];

// ── Matching helpers ──────────────────────────────────────────────────────────

const UNIT_WORDS = new Set([
  "bowl", "bowls", "cup", "cups", "plate", "plates", "glass", "glasses",
  "piece", "pieces", "slice", "slices", "serving", "servings", "helping",
  "of", "the", "some", "small", "large", "medium", "big", "full",
]);

const WRITTEN_NUMBERS: Record<string, number> = {
  half: 0.5, quarter: 0.25, one: 1, two: 2, three: 3, four: 4, five: 5, six: 6,
};

// Strip trailing 's' to normalize plurals for matching (e.g. "eggs" → "egg", "rotis" → "roti")
function normalizeSingular(w: string): string {
  if (w.length >= 4 && w.endsWith("s") && !w.endsWith("ss")) return w.slice(0, -1);
  return w;
}

function extractQuantity(text: string): [number, string] {
  // Numeric at start: "2 chapati", "1.5 cup rice"
  const numMatch = text.match(/^(\d+(?:\.\d+)?)\s*(.*)/s);
  if (numMatch) return [parseFloat(numMatch[1]), numMatch[2]];
  // Written numbers at start: "two eggs", "half chapati"
  for (const [word, num] of Object.entries(WRITTEN_NUMBERS)) {
    if (text.startsWith(word + " ") || text === word) {
      return [num, text.slice(word.length).trimStart()];
    }
  }
  return [1, text];
}

function stripUnits(text: string): string {
  return text
    .split(" ")
    .filter(w => w.length > 0 && !UNIT_WORDS.has(w))
    .join(" ")
    .trim();
}

function scoreMatch(query: string, entry: FoodEntry): number {
  const nq = normalizeSingular(query);

  // Exact match on name (with and without plural normalization)
  if (query === entry.name || nq === entry.name) return 1.0;

  // Exact match on any alias
  for (const alias of entry.aliases) {
    if (query === alias || nq === alias || query === normalizeSingular(alias)) return 1.0;
  }

  // All significant words in the query must appear in the entry's word set
  const queryWords = query.split(" ").filter(w => w.length > 2);
  if (queryWords.length === 0) return 0;

  const entryWords = new Set([
    ...entry.name.split(" "),
    ...entry.aliases.flatMap(a => a.split(" ")),
  ]);

  const allMatch = queryWords.every(w => {
    const nw = normalizeSingular(w);
    return entryWords.has(w) || entryWords.has(nw);
  });

  if (!allMatch) return 0;
  // All query words found — longer queries are more confident
  return queryWords.length >= 2 ? 0.85 : 0.7;
}

function matchSegment(segment: string, threshold = 0.5): { entry: FoodEntry; quantity: number } | null {
  const [qty, rest] = extractQuantity(segment.trim().toLowerCase());
  const query = stripUnits(rest).trim();
  if (!query) return null;

  let best: FoodEntry | null = null;
  let bestScore = 0;
  for (const entry of FOOD_DB) {
    const score = scoreMatch(query, entry);
    if (score > bestScore) {
      bestScore = score;
      best = entry;
    }
  }

  if (bestScore < threshold || !best) return null;
  return { entry: best, quantity: qty };
}

function buildResult(
  matches: Array<{ entry: FoodEntry; quantity: number }>,
): LocalFoodResult {
  const result: LocalFoodResult = {
    description: matches
      .map(m => (m.quantity !== 1 ? `${m.quantity}× ${m.entry.name}` : m.entry.name))
      .join(" + "),
    calories: 0, protein: 0, carbs: 0, fiber: 0, sugar: 0,
  };
  for (const { entry, quantity } of matches) {
    result.calories += Math.round(entry.calories * quantity);
    result.protein  += Math.round(entry.protein  * quantity);
    result.carbs    += Math.round(entry.carbs    * quantity);
    result.fiber    += Math.round(entry.fiber    * quantity);
    result.sugar    += Math.round(entry.sugar    * quantity);
  }
  return result;
}

function tryMatchAll(
  segs: string[],
  threshold = 0.5,
): Array<{ entry: FoodEntry; quantity: number }> | null {
  const matches: Array<{ entry: FoodEntry; quantity: number }> = [];
  for (const seg of segs) {
    const m = matchSegment(seg, threshold);
    if (!m) return null;
    matches.push(m);
  }
  return matches.length > 0 ? matches : null;
}

export interface LocalFoodResult {
  description: string;
  calories: number;
  protein: number;
  carbs: number;
  fiber: number;
  sugar: number;
}

export function lookupLocalFood(description: string): LocalFoodResult | null {
  const normalized = description.trim().toLowerCase();

  // Pass 1: split on explicit connectors ("and", "with", "+", "&", comma)
  const explicitSegs = normalized.split(/\s+(?:and|with|\+|&)\s+|,\s*/);
  const result1 = tryMatchAll(explicitSegs, 0.5);
  if (result1) return buildResult(result1);

  // Pass 2: if single segment with multiple words, try splitting at every word boundary
  // (handles "2 chapati dal", "egg bhurji roti", "palak paneer 2 roti" etc.)
  if (explicitSegs.length === 1) {
    const words = normalized.split(/\s+/);
    for (let i = 1; i < words.length; i++) {
      const part1 = words.slice(0, i).join(" ");
      const part2 = words.slice(i).join(" ");
      // Use higher threshold to avoid false positives on short/partial words
      const result2 = tryMatchAll([part1, part2], 0.75);
      if (result2) return buildResult(result2);
    }
  }

  return null;
}
