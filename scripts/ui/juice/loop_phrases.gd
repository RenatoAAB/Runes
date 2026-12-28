extends RefCounted

## Frases da página que gira atrás do salto. Edite à vontade: a página se ajusta à quantidade.
## Frases curtas funcionam melhor, até uns 25 caracteres. "%s" vira o número de runas destruídas.
const LINES: Array[String] = [
	# A porta
	"a porta abriu", "%s runas pagaram", "ninguém devia abrir", "a luz achou uma fresta",
	"não olhe para trás", "nada volta inteiro", "a porta também olha", "isto era proibido",
	"alguém abriu antes", "o caminho fica marcado", "atravessar tem preço", "você não devia saber",
	# Os mundos
	"este mundo fica", "alguém notou", "eles viram a luz", "outra Torre acendeu",
	"miraram em você", "o céu caiu lá", "lá também é noite", "há mais mundos acesos",
	"quem limpa, suja outro", "a mancha foi a algum lugar", "agora sabem o caminho", "ninguém venceu ainda",
	# A Torre e o que está preso nela
	"a Torre já estava aqui", "a Torre nunca dorme", "algo mora na luz", "não tem nome",
	"não cabe num nome", "ela não pediu para vir", "foi presa, não morta", "ela conta as runas",
	"a ordem cobra", "a luz não é sua", "ela lê você", "a Torre está acesa",
	# Você
	"você de novo", "você pediu para ver", "você lembra", "o painel esquece",
	"quantas mãos iguais", "outro você ficou", "você já esteve aqui", "essa mão é sua",
	"ninguém te chamou", "você ainda está lá", "este não é o primeiro", "falta você",
]
## Usada no lugar da frase com "%s" quando só uma runa foi destruída.
const SINGLE := "uma runa pagou"
const NUMBERS := ["", "uma", "duas", "três", "quatro", "cinco", "seis", "sete", "oito", "nove", "dez", "onze", "doze"]

static func resolved(line: String, destroyed: int) -> String:
	if not "%s" in line:
		return line
	if destroyed == 1:
		return SINGLE
	return line % (NUMBERS[destroyed] if destroyed > 1 and destroyed < NUMBERS.size() else "muitas")
