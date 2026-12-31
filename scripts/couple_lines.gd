extends RefCounted
## What Asylbek and Gulzhan say to each other and to the heroes. The server picks a quarrel and its line, see
## married_couple.gd, and every game finds the words here, so all players see the same scene.

const WIFE := 0
const HUSBAND := 1
const SPEAKER := 0
const RU := 1
const EN := 2
const BLOW := 3

## Each line: who speaks, Russian, English, and whether the ladle falls. A quarrel always ends in peace.
const QUARRELS := [
	[
		[WIFE, "Асылбек! Где дрова?", "Asylbek! Where is the firewood?", false],
		[HUSBAND, "Жаным, я только присел…", "Darling, I have only just sat down…", false],
		[WIFE, "Ты с утра только присел!", "You have only just sat down since morning!", true],
		[HUSBAND, "Ойбай! Люди же смотрят!", "Ouch! People are watching!", false],
		[WIFE, "Ладно. Иди ешь, остынет.", "All right. Go and eat before it gets cold.", false],
	],
	[
		[WIFE, "Ты кому сейчас улыбался?", "Who were you smiling at?", false],
		[HUSBAND, "Козе! Клянусь, козе!", "A goat! I swear, a goat!", false],
		[WIFE, "У нас нет козы!", "We have no goat!", true],
		[HUSBAND, "Ай! Значит, тебе, жаным!", "Ow! Then it was you, darling!", false],
		[WIFE, "То-то же. Шапку поправь, красавец.", "That's better. Fix your hat, handsome.", false],
	],
	[
		[WIFE, "Кто съел всё мясо из котла?", "Who ate all the meat from the pot?", false],
		[HUSBAND, "Может, варвары?", "Raiders, perhaps?", false],
		[WIFE, "У варваров усы в жиру?", "Do raiders have a greasy moustache?", true],
		[HUSBAND, "Ой! Так вкусно же готовишь!", "Ow! It's because you cook so well!", false],
		[WIFE, "Подлиза. Завтра сварю побольше.", "Flatterer. I'll cook more tomorrow.", false],
	],
	[
		[HUSBAND, "Я в доме хозяин!", "I am the master of the house!", false],
		[WIFE, "Что-что ты сказал?", "What did you just say?", false],
		[HUSBAND, "Говорю, хозяйка у нас хорошая…", "I said we have a good mistress…", false],
		[WIFE, "Громче, чтобы все слышали!", "Louder, so that everybody hears!", true],
		[HUSBAND, "Лучшая хозяйка на свете!", "The best mistress in the world!", false],
		[WIFE, "Вот за это и люблю.", "That is why I love you.", false],
	],
	[
		[WIFE, "Крыша течёт, а он сидит!", "The roof leaks, and he sits here!", false],
		[HUSBAND, "Так дождя же нет.", "But it isn't raining.", false],
		[WIFE, "А когда пойдёт, поздно будет!", "When it rains, it will be too late!", true],
		[HUSBAND, "Понял! Завтра с утра полезу!", "I see! I'll climb up tomorrow morning!", false],
		[WIFE, "Только осторожно. Ты у меня один.", "Be careful, though. I have only one of you.", false],
	],
	[
		[WIFE, "Опять на меня всем жаловался?", "Complaining about me to everybody again?", false],
		[HUSBAND, "Кто? Я? Никогда!", "Who? Me? Never!", false],
		[WIFE, "Вся деревня рассказывает!", "The whole village talks about it!", true],
		[HUSBAND, "Ай-ай! Я хвалил! Просто громко!", "Ow! I was praising you! Just loudly!", false],
		[WIFE, "Горе моё. Дай хоть обниму.", "You are my misery. Come here, let me hug you.", false],
	],
	[
		[WIFE, "Где моё ведро?", "Where is my bucket?", false],
		[HUSBAND, "Оно… ушло на рыбалку.", "It… went fishing.", false],
		[WIFE, "И ты вместе с ним?", "And you with it?", true],
		[HUSBAND, "Ойбай! Рыбу-то я тебе ловил!", "Ouch! I was catching the fish for you!", false],
		[WIFE, "Одну? С палец? Ох, добытчик мой.", "One? The size of a finger? Oh, my provider.", false],
	],
	[
		[HUSBAND, "Гульжан, а помнишь нашу свадьбу?", "Gulzhan, do you remember our wedding?", false],
		[WIFE, "Помню. Ты и тогда опоздал!", "I do. You were late even then!", true],
		[HUSBAND, "Ай! Я цветы искал!", "Ow! I was looking for flowers!", false],
		[WIFE, "Репейник ты принёс.", "You brought burdock.", false],
		[HUSBAND, "Зато от всего сердца.", "But with all my heart.", false],
		[WIFE, "До сих пор храню, дурачок.", "I still keep it, silly.", false],
	],
	[
		[WIFE, "Почему сапоги у очага?", "Why are the boots by the hearth?", false],
		[HUSBAND, "Сушатся, жаным.", "They are drying, darling.", false],
		[WIFE, "В моём котле?!", "In my pot?!", true],
		[HUSBAND, "Ай! Я его потом помыл бы!", "Ow! I would have washed it!", false],
		[WIFE, "Мой сейчас. А я воды подогрею.", "Wash it now. I'll warm the water.", false],
	],
	[
		[WIFE, "Тебе что сказали? Шарф надеть!", "What did I tell you? Put on a scarf!", false],
		[HUSBAND, "Да мне не холодно!", "But I'm not cold!", false],
		[WIFE, "Мне за тебя холодно!", "I am cold for you!", true],
		[HUSBAND, "Уже теплее, спасибо!", "It's warmer already, thank you!", false],
		[WIFE, "Заболеешь, сама тебя прибью.", "If you fall ill, I'll finish you myself.", false],
		[HUSBAND, "Слышали? Любит!", "Did you hear? She loves me!", false],
	],
]

## Asylbek tells his troubles to a hero while his wife is away.
const COMPLAINTS := [
	["Бьёт она меня. Половником! Представляешь?", "She beats me. With a ladle! Can you imagine?"],
	["Тише… Гульжан не видишь? Тогда расскажу.", "Hush… Is Gulzhan around? No? Then listen."],
	["Варвары раз в два дня, а жена каждый день.", "Raiders come every other day. My wife, daily."],
	["Возьми меня в поход! Хоть отдохну немного.", "Take me on a journey! I need some rest."],
	["У меня шишка. Скажи всем, что это варвар.", "I have a bump. Tell them a raider did it."],
	["Вчера за дрова, сегодня за воду. Завтра за что?", "Firewood yesterday, water today. What's next?"],
	["Щит мне нужен не от варваров, а от половника.", "I need a shield against the ladle, not raiders."],
	["Сам её выбирал. Никто не заставлял. Эх…", "I chose her myself. Nobody made me. Ah…"],
	["Рука у неё тяжёлая, а сердце мягкое.", "Her hand is heavy, but her heart is soft."],
	["Ругает, а сама лучший кусок мне кладёт.", "She scolds me and gives me the best piece."],
	["Без неё я бы пропал. Только ей не говори.", "I'd be lost without her. Don't tell her."],
	["Бьёт, значит, замечает. Я так себе говорю.", "If she hits, she cares. So I tell myself."],
]
## The same man when she stands beside.
const PRAISE := [
	["Жена у меня золото! Правда, жаным?", "My wife is pure gold! Right, darling?"],
	["Я как раз говорил, какая ты добрая!", "I was just saying how kind you are!"],
	["Я не жаловался. Я хвастался!", "I was not complaining. I was boasting!"],
	["Уже иду, жаным! Уже бегу!", "I'm coming, darling! I'm running!"],
	["Кто меня бьёт? Никто! Это я сам упал.", "Who beats me? Nobody! I fell down."],
	["Мигни, если она стоит за спиной…", "Blink if she is standing behind me…"],
]
const GULZHAN_GREETS := [
	["Мужа моего не видели? Опять где-то присел.", "Have you seen my husband? Sitting somewhere again."],
	["Он вам жаловался? Врёт. Я его пальцем не трону!", "Did he complain? He lies. I never lay a finger on him!"],
	["Худой какой стал. Надо ему супа сварить.", "He has grown so thin. I must cook him some soup."],
	["Ругаю, потому что люблю. Чужого бы не ругала.", "I scold because I love. I'd not scold a stranger."],
	["Половник у меня для супа. Ну, и для мужа.", "The ladle is for soup. Well, and for my husband."],
	["Смотрите мне, берегите моего Асылбека!", "Mind you, take good care of my Asylbek!"],
]
const AT_GATE := {
	"asylbek": [
		["Пустите нас! Жена говорит, я виноват, что далеко.", "Let us in! My wife says the long road is my fault."],
		["Нам бы избу. Одну на двоих. Крепкую!", "We need a cottage. One for two. A sturdy one!"],
	],
	"gulzhan": [
		["Мы вдвоём. Он тихий, я за него говорю.", "There are two of us. He is quiet, I do the talking."],
		["Асылбек, стой прямо! На нас люди смотрят.", "Asylbek, stand straight! People are looking."],
	],
}
## The raid is near. She says the first words and he the second ones.
const FLIGHT := {
	"gulzhan": [
		["Асылбек! В дом, живо!", "Asylbek! Inside, now!"],
		["За мной держись, горе моё!", "Stay behind me, my misery!"],
		["Кто мужа тронет, половником получит!", "Touch my husband and you'll taste the ladle!"],
	],
	"asylbek": [
		["Бегу, жаным, бегу!", "Running, darling, running!"],
		["Варвары! Гульжан, спаси!", "Raiders! Gulzhan, save me!"],
		["Их-то она меньше моего пугает!", "They scare her less than I do!"],
	],
}
## One of the two is no more.
const WIDOWED := {
	"asylbek": [
		["Тихо стало. Никто не ругает…", "It is so quiet. Nobody scolds me…"],
		["Пусть бы била, лишь бы была.", "Let her beat me, if only she were here."],
		["Половник её храню. Рука не поднимается убрать.", "I keep her ladle. I can't put it away."],
	],
	"gulzhan": [
		["Кого я теперь ругать буду…", "Whom shall I scold now…"],
		["Всё сапоги его сушу. По привычке.", "I still dry his boots. Out of habit."],
		["Ни разу не сказала ему, какой он хороший.", "I never told him how good he was."],
	],
}

static func column(language: String) -> int:
	return 0 if language == "ru" else 1
