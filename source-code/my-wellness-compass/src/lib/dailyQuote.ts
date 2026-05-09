// A rotating one-quote-a-day pool. Mix of witty, inspiring, dumb, chill, badass.
// Picked deterministically from the date so it's stable within a day and
// different the next.

export interface DailyQuote {
  text: string;
  author: string;
}

const QUOTES: DailyQuote[] = [
  { text: "I have not failed. I've just found 10,000 ways that won't work.", author: "Thomas Edison" },
  { text: "Whether you think you can, or you think you can't — you're right.", author: "Henry Ford" },
  { text: "Be yourself; everyone else is already taken.", author: "Oscar Wilde" },
  { text: "I'm not lazy. I'm on energy-saving mode.", author: "Anonymous" },
  { text: "Do one thing every day that scares you.", author: "Eleanor Roosevelt" },
  { text: "I'm the boss of me.", author: "Beyoncé" },
  { text: "Life is what happens when you're busy making other plans.", author: "John Lennon" },
  { text: "If you're going through hell, keep going.", author: "Winston Churchill" },
  { text: "The only way to do great work is to love what you do.", author: "Steve Jobs" },
  { text: "I can resist anything except temptation.", author: "Oscar Wilde" },
  { text: "Done is better than perfect.", author: "Sheryl Sandberg" },
  { text: "Float like a butterfly, sting like a bee.", author: "Muhammad Ali" },
  { text: "I came, I saw, I conquered.", author: "Julius Caesar" },
  { text: "Not all those who wander are lost.", author: "J.R.R. Tolkien" },
  { text: "I'm not arguing, I'm just explaining why I'm right.", author: "Anonymous" },
  { text: "You miss 100% of the shots you don't take.", author: "Wayne Gretzky" },
  { text: "Stay hungry. Stay foolish.", author: "Steve Jobs" },
  { text: "I'm too busy working on my own grass to notice if yours is greener.", author: "Anonymous" },
  { text: "The future belongs to those who believe in the beauty of their dreams.", author: "Eleanor Roosevelt" },
  { text: "Sleep is my drug, my bed is my dealer, and my alarm clock is the police.", author: "Anonymous" },
  { text: "I am not a product of my circumstances. I am a product of my decisions.", author: "Stephen Covey" },
  { text: "I drink coffee for your protection.", author: "Anonymous" },
  { text: "In the middle of difficulty lies opportunity.", author: "Albert Einstein" },
  { text: "I'm not weird. I'm a limited edition.", author: "Anonymous" },
  { text: "It always seems impossible until it's done.", author: "Nelson Mandela" },
  { text: "I have nothing to declare except my genius.", author: "Oscar Wilde" },
  { text: "Champions keep playing until they get it right.", author: "Billie Jean King" },
  { text: "Be the energy you want to attract.", author: "Anonymous" },
  { text: "I'd rather regret the things I've done than regret the things I haven't.", author: "Lucille Ball" },
  { text: "Some days you're the pigeon, some days you're the statue.", author: "Anonymous" },
  { text: "If opportunity doesn't knock, build a door.", author: "Milton Berle" },
  { text: "I am deliberate and afraid of nothing.", author: "Audre Lorde" },
  { text: "Why fit in when you were born to stand out?", author: "Dr. Seuss" },
  { text: "I'm on a seafood diet. I see food and I eat it.", author: "Anonymous" },
  { text: "Either you run the day or the day runs you.", author: "Jim Rohn" },
  { text: "Well-behaved women seldom make history.", author: "Laurel Thatcher Ulrich" },
  { text: "I came here to chew bubblegum and kick ass — and I'm all out of bubblegum.", author: "Roddy Piper" },
  { text: "Rest when you're weary. Refresh and renew yourself.", author: "Ralph Marston" },
  { text: "Naps are tiny vacations.", author: "Anonymous" },
  { text: "I am, somehow, less interested in the weight and convolutions of Einstein's brain than in the certainty that people of equal talent have lived and died in cotton fields and sweatshops.", author: "Stephen Jay Gould" },
  { text: "The best way out is always through.", author: "Robert Frost" },
  { text: "I exist as I am, that is enough.", author: "Walt Whitman" },
  { text: "Hard times create strong women.", author: "Anonymous" },
  { text: "I don't need an alarm clock. My ideas wake me.", author: "Ray Bradbury" },
  { text: "Live as if you were to die tomorrow. Learn as if you were to live forever.", author: "Mahatma Gandhi" },
  { text: "The mountains are calling and I must go.", author: "John Muir" },
  { text: "I'm not bossy, I'm the boss.", author: "Beyoncé" },
  { text: "Tomorrow is the first blank page of a 365-page book. Write a good one.", author: "Brad Paisley" },
  { text: "She believed she could, so she did.", author: "R.S. Grey" },
  { text: "I'd give up chocolate, but I'm no quitter.", author: "Anonymous" },
  { text: "Don't count the days, make the days count.", author: "Muhammad Ali" },
  { text: "I came. I saw. I made it awkward.", author: "Anonymous" },
  { text: "Discipline is choosing between what you want now and what you want most.", author: "Abraham Lincoln" },
  { text: "Here's to strong women: may we know them, may we be them, may we raise them.", author: "Anonymous" },
  { text: "I am rare and irreplaceable; I am unique; my real self is wonderful.", author: "Yoko Ono" },
  { text: "If you obey all the rules, you miss all the fun.", author: "Katharine Hepburn" },
  { text: "Just keep swimming.", author: "Dory" },
];

/** Stable hash of a YYYY-MM-DD date string. */
function hashDate(iso: string): number {
  let h = 0;
  for (let i = 0; i < iso.length; i++) {
    h = (h * 31 + iso.charCodeAt(i)) >>> 0;
  }
  return h;
}

export function getDailyQuote(date: Date = new Date()): DailyQuote {
  const iso = date.toISOString().slice(0, 10);
  return QUOTES[hashDate(iso) % QUOTES.length];
}