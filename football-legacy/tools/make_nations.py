#!/usr/bin/env python3
"""Genera data/nations.json: selecciones con jugadores de nombre inventado.

Cada nombre combina un nombre de pila y un apellido corrientes del país, elegidos al azar
con una semilla fija (siempre sale lo mismo). Las listas no llevan apellidos asociados a
futbolistas conocidos, y las combinaciones que coinciden con jugadores famosos se
descartan (BLOCKED). Si aun así alguna coincidiera con una persona real, es casualidad.

Los colores de las camisetas son los colores nacionales; no se usan escudos de federación.
El aspecto de cada jugador (tono de piel y, en algunos casos, color de pelo) se fija en el
bloque "look"; el resto lo genera el juego a partir del nombre.

Uso: python3 tools/make_nations.py
"""
import json
import os
import random

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
OUT = os.path.join(ROOT, "data", "nations.json")

LINEUPS = {
    "4-3-3": ["GK", "RB", "CB", "CB", "LB", "DM", "CM", "CM", "RW", "LW", "ST"],
    "4-2-3-1": ["GK", "RB", "CB", "CB", "LB", "DM", "CM", "RW", "AM", "LW", "ST"],
    "4-4-2": ["GK", "RB", "CB", "CB", "LB", "RM", "CM", "CM", "LM", "ST", "ST"],
    "3-5-2": ["GK", "CB", "CB", "CB", "RM", "DM", "CM", "CM", "LM", "ST", "ST"],
    "4-1-2-1-2": ["GK", "RB", "CB", "CB", "LB", "DM", "CM", "CM", "AM", "ST", "ST"],
}
NUMBERS = {"GK": [1], "RB": [2], "LB": [3], "CB": [4, 5, 6], "DM": [6, 5], "CM": [8, 14, 16],
           "RM": [7], "LM": [11], "RW": [7], "LW": [11], "AM": [10], "ST": [9, 10, 19]}

# Combinaciones que coinciden con futbolistas conocidos: se vuelven a sortear.
BLOCKED = {
    "Diego López", "Sergio García", "Raúl García", "Jorge Molina", "Rubén Castro", "Lucas Vázquez",
    "Lucas Pérez", "Borja Iglesias", "Rubén Blanco", "Adrián López", "Víctor Sánchez", "Rafael Márquez",
    "Pablo Hernández", "Víctor Ruiz", "Iván Campos", "Matteo Ricci", "Andrea Conti", "Patrick Herrmann",
    "Tom Davies", "Will Hughes", "Scott Parker", "Lewis Hall", "Liam Cooper", "Dan Ward", "Jack Wilson",
    "Matt Holland", "Hugo Almeida", "Paulo Ferreira", "Tiago Mendes", "André Gomes", "Tomás Esteves",
    "Luis Chávez", "Jorge Sánchez", "Carlos Sánchez", "Juan Cuadrado", "Moussa Sow", "Abdoulaye Seck",
    "Habib Diallo", "Fallou Diagne", "Mbaye Diagne", "Cheikh Ndoye", "Assane Diao", "Amadou Diallo",
    "Ibrahima Sy", "Mamadou Diallo", "Lukas Klostermann", "Daniel Bauer", "Marco Rossi", "Luca Caldirola",
    "Jonas Hofmann", "Florian Neuhaus", "Felix Götze", "Tobias Strobl", "Felix Wolf", "Jan Koch",
    "Kevin Mier", "Daniel Muñoz", "Carlos Cuesta", "Juan Pablo Ramírez", "Takumi Minamino",
    "Ko Itakura", "Yuki Kobayashi", "Kenta Inoue", "Daiki Hashioka", "Shota Arai", "Ren Kato",
    "Pablo Durán", "Mauricio Lemos", "Sebastián Sosa", "Matheus Cunha", "Rafael Santos", "Lucas Lima",
    "Matthias Mayer", "Christian Keller", "Diogo Gonçalves", "Andrés Rentería",
}

NATIONS = [
    {
        "id": "brasil", "name": "Brasil", "short": "BRA", "country": "Brasil", "flag": "brasil",
        "primary_color": "#F2CC1D", "secondary_color": "#1C9A4C", "formation": "4-2-3-1", "rating": 84,
        "kit": {"shorts_color": "#1F4FA0", "socks_color": "#FFFFFF", "trim_color": "#1C9A4C", "number_color": "#1F4FA0"},
        "skin": [1, 2, 2, 2, 2, 1],
        "first": ["Rafael", "Gabriel", "Matheus", "Felipe", "Gustavo", "Leandro", "Rodrigo", "André", "Caio",
                  "Eduardo", "Henrique", "Igor", "Leonardo", "Murilo", "Otávio", "Renan", "Sérgio", "Vítor",
                  "Wesley", "Yuri", "Fernando", "Guilherme", "Júlio", "Mauro", "Nícolas", "Ramon", "Samuel",
                  "Talles", "Vagner", "Cauã", "Davi", "Emerson", "Lucas"],
        "last": ["Almeida", "Barbosa", "Cardoso", "Castro", "Correia", "Dias", "Duarte", "Farias",
                 "Fonseca", "Freitas", "Lacerda", "Lima", "Macedo", "Matos", "Medeiros", "Monteiro",
                 "Nascimento", "Nogueira", "Pacheco", "Peixoto", "Prado", "Queiroz", "Rezende", "Sampaio",
                 "Siqueira", "Tavares", "Teixeira", "Valadares", "Vasconcelos", "Brandão", "Coelho"],
    },
    {
        "id": "alemania", "name": "Alemania", "short": "ALE", "country": "Alemania", "flag": "alemania",
        "primary_color": "#F4F4F2", "secondary_color": "#151515", "formation": "4-2-3-1", "rating": 82,
        "kit": {"shorts_color": "#151515", "socks_color": "#F4F4F2", "trim_color": "#151515"},
        "skin": [3, 3, 1, 1, 1, 1],
        "first": ["Lukas", "Jonas", "Tobias", "Felix", "Florian", "Jan", "Tim", "Sebastian", "Moritz",
                  "Dominik", "Fabian", "Marcel", "Dennis", "Stefan", "Christian", "Matthias", "Markus",
                  "Benedikt", "Jannik", "Lennart", "Henrik", "Malte", "Torben", "Sven", "Ole", "Nils"],
        "last": ["Becker", "Hoffmann", "Schäfer", "Bauer", "Richter", "Klein", "Schröder", "Neumann",
                 "Schwarz", "Zimmermann", "Braun", "Krüger", "Hartmann", "Lange", "Schmitt", "Krause",
                 "Köhler", "Walter", "König", "Mayer", "Huber", "Kaiser", "Fuchs", "Peters", "Scholz",
                 "Weiß", "Jung", "Hahn", "Vogel", "Friedrich", "Keller", "Günther", "Berger", "Winkler",
                 "Roth", "Lorenz", "Baumann", "Franke", "Albrecht", "Schuster", "Ludwig", "Böhm",
                 "Winter", "Kraus", "Vogt", "Stein", "Jäger", "Seidel", "Heinrich", "Haas", "Graf"],
    },
    {
        "id": "espana", "name": "España", "short": "ESP", "country": "España", "flag": "espana",
        "primary_color": "#C8102E", "secondary_color": "#F1BF00", "formation": "4-3-3", "rating": 83,
        "kit": {"shorts_color": "#1B2A5A", "socks_color": "#1B2A5A", "trim_color": "#F1BF00", "number_color": "#F1BF00"},
        "skin": [2, 4, 2, 1, 1, 0],
        "first": ["Alejandro", "Pablo", "Daniel", "Adrián", "Álvaro", "Rubén", "Iván", "Óscar", "Marcos",
                  "Hugo", "Mario", "Jorge", "Víctor", "Alberto", "Héctor", "Gonzalo", "Ignacio", "Jaime",
                  "Manuel", "Nicolás", "Samuel", "Tomás", "Unai", "Aitor", "Enrique", "Fermín", "Martín"],
        "last": ["López", "Gómez", "Díaz", "Moreno", "Muñoz", "Romero", "Gutiérrez", "Navarro", "Domínguez",
                 "Gil", "Serrano", "Molina", "Morales", "Ortega", "Delgado", "Ortiz", "Rubio", "Marín",
                 "Sanz", "Medina", "Garrido", "Cortés", "Castillo", "Lozano", "Cano", "Prieto", "Méndez",
                 "Calvo", "Gallego", "León", "Peña", "Flores", "Cabrera", "Campos", "Vega", "Fuentes",
                 "Nieto", "Aguilar", "Pascual", "Herrero", "Montero", "Hidalgo", "Ibáñez", "Ferrer",
                 "Durán", "Benítez", "Mora", "Vicente", "Arias", "Carmona", "Crespo", "Román", "Pastor"],
    },
    {
        "id": "inglaterra", "name": "Inglaterra", "short": "ING", "country": "Inglaterra", "flag": "inglaterra",
        "primary_color": "#F5F5F5", "secondary_color": "#1B2A5A", "formation": "4-3-3", "rating": 83,
        "kit": {"shorts_color": "#1B2A5A", "socks_color": "#F5F5F5", "trim_color": "#C8102E"},
        "skin": [3, 2, 1, 1, 2, 1],
        "first": ["Jack", "Tom", "Ben", "Sam", "Joe", "Luke", "Matt", "Josh", "Adam", "Callum", "Connor",
                  "Lewis", "Liam", "Nathan", "Owen", "Tyler", "Alfie", "Archie", "Charlie", "Elliot",
                  "Freddie", "George", "Henry", "Max", "Oliver", "Rory", "Toby", "Zach", "Harvey", "Ethan"],
        "last": ["Clarke", "Turner", "Hill", "Morris", "Ward", "Watson", "Bennett", "Bailey", "Price",
                 "Wood", "Harris", "Lewis", "Jackson", "Edwards", "Roberts", "Evans", "Allen", "Mitchell",
                 "Carter", "Stewart", "Murray", "Marshall", "Simpson", "Holmes", "Fisher", "Lloyd",
                 "Knight", "Booth", "Barker", "Harvey", "Gibson", "Russell", "Chapman", "Webb", "Fox",
                 "Ellis", "Atkinson", "Bradley", "Lawrence", "Payne", "Grant", "Riley", "Lane", "Burton",
                 "Moss", "Spencer", "Kirby", "Pollard", "Hartley", "Kemp", "Cross", "Holt", "Bates", "Nash"],
    },
    {
        "id": "portugal", "name": "Portugal", "short": "POR", "country": "Portugal", "flag": "portugal",
        "primary_color": "#A6192E", "secondary_color": "#046A38", "formation": "4-3-3", "rating": 82,
        "kit": {"shorts_color": "#046A38", "socks_color": "#A6192E", "trim_color": "#E8B923", "number_color": "#E8B923"},
        "skin": [1, 4, 2, 1, 1, 1],
        "first": ["Diogo", "Tiago", "André", "Rui", "Hugo", "Miguel", "Rafael", "Vítor", "Fábio", "Sérgio",
                  "Duarte", "Martim", "Tomás", "Rodrigo", "Afonso", "Luís", "Filipe", "Hélder", "Daniel",
                  "Henrique", "Gil", "Lourenço", "Salvador", "Vasco", "Francisco"],
        "last": ["Pereira", "Oliveira", "Sousa", "Rodrigues", "Martins", "Gonçalves", "Lopes", "Marques",
                 "Almeida", "Ribeiro", "Pinto", "Teixeira", "Moreira", "Correia", "Nunes", "Soares",
                 "Monteiro", "Cardoso", "Rocha", "Raposo", "Coelho", "Cunha", "Pires", "Simões", "Antunes",
                 "Matos", "Fonseca", "Morais", "Machado", "Barbosa", "Tavares", "Brito", "Azevedo",
                 "Magalhães", "Leite", "Faria", "Batista", "Henriques", "Amaral", "Loureiro", "Pacheco",
                 "Branco", "Domingues", "Barros", "Miranda", "Figueiredo"],
    },
    {
        "id": "paises_bajos", "name": "Países Bajos", "short": "PBA", "country": "Países Bajos", "flag": "paises_bajos",
        "primary_color": "#F36C21", "secondary_color": "#1B1B1B", "formation": "4-3-3", "rating": 81,
        "kit": {"shorts_color": "#1B1B1B", "socks_color": "#F36C21", "trim_color": "#1B1B1B"},
        "skin": [3, 2, 1, 1, 2, 1],
        "first": ["Daan", "Bram", "Lars", "Thijs", "Jesse", "Ruben", "Stijn", "Joost", "Niels", "Bas", "Koen",
                  "Rick", "Sander", "Jeroen", "Pim", "Floris", "Teun", "Gijs", "Jelle", "Joris", "Maarten",
                  "Mees", "Rens", "Tijn", "Wessel", "Siem", "Hidde"],
        "last": ["Jansen", "van den Berg", "Bakker", "Visser", "Smit", "Meijer", "Mulder", "de Groot", "Bos",
                 "Vos", "Hendriks", "van Leeuwen", "Dekker", "Brouwer", "de Wit", "Dijkstra", "Smits",
                 "de Graaf", "van der Meer", "van der Linden", "Kok", "Jacobs", "de Haan", "Vermeulen",
                 "van den Heuvel", "van der Veen", "van den Broek", "de Bruin", "van der Heijden",
                 "van Beek", "Willems", "van Vliet", "Hoekstra", "Maas", "Verhoeven", "Koster", "van Dam",
                 "van der Wal", "Prins", "Blom", "Huisman", "de Lange", "Kuiper", "Veenstra", "Kramer",
                 "Scholten", "Martens", "Vonk", "Groen", "Gerritsen", "Evers", "Postma", "Molenaar"],
    },
    {
        "id": "italia", "name": "Italia", "short": "ITA", "country": "Italia", "flag": "italia",
        "primary_color": "#1E5BC6", "secondary_color": "#FFFFFF", "formation": "3-5-2", "rating": 80,
        "kit": {"shorts_color": "#FFFFFF", "socks_color": "#1E5BC6", "trim_color": "#FFFFFF"},
        "skin": [2, 4, 2, 1, 0, 0],
        "first": ["Matteo", "Lorenzo", "Davide", "Simone", "Stefano", "Luca", "Marco", "Federico", "Riccardo",
                  "Michele", "Gabriele", "Nicola", "Tommaso", "Emanuele", "Giacomo", "Edoardo", "Filippo",
                  "Pietro", "Salvatore", "Vincenzo", "Raffaele", "Massimo", "Antonio", "Mattia", "Alessio"],
        "last": ["Russo", "Ferrari", "Esposito", "Bianchi", "Romano", "Colombo", "Marino", "Greco", "Gallo",
                 "De Luca", "Giordano", "Rizzo", "Lombardi", "Moretti", "Barbieri", "Fontana", "Santoro",
                 "Mariani", "Rinaldi", "Caruso", "Galli", "Martini", "Leone", "Longo", "Vitale", "Serra",
                 "Coppola", "De Santis", "D'Angelo", "Parisi", "Ferraro", "Fabbri", "Bianco", "Marini",
                 "Grasso", "Valentini", "Messina", "Sala", "De Rosa", "Palumbo", "Sanna", "Farina", "Rizzi",
                 "Monti", "Cattaneo", "Morelli", "Amato", "Silvestri", "Mazza", "Testa", "Pellegrino",
                 "Carbone", "Giuliani", "Benedetti", "Barone", "Rossetti", "Montanari", "Guerra", "Palmieri"],
    },
    {
        "id": "croacia", "name": "Croacia", "short": "CRO", "country": "Croacia", "flag": "croacia",
        "primary_color": "#D52B1E", "secondary_color": "#FFFFFF", "formation": "4-3-3", "rating": 80,
        "kit": {"pattern": "checks", "stripes": 5, "shorts_color": "#FFFFFF", "socks_color": "#1E3A8A",
                "trim_color": "#1E3A8A", "number_color": "#1E3A8A"},
        "skin": [5, 3, 0, 0, 0, 0],
        "first": ["Marko", "Josip", "Mateo", "Ante", "Nikola", "Filip", "Tomislav", "Dario", "Stipe", "Petar",
                  "Dino", "Kristijan", "Hrvoje", "Igor", "Zvonimir", "Dejan", "Marin", "Toni", "Lovro",
                  "Duje", "Mislav", "Matija", "Antonio", "Karlo", "Roko"],
        "last": ["Horvat", "Kovačević", "Babić", "Marić", "Jurić", "Novak", "Knežević", "Vuković", "Marković",
                 "Petrović", "Matić", "Tomić", "Pavlović", "Božić", "Blažević", "Grgić", "Pavić", "Radić",
                 "Kralj", "Jukić", "Šarić", "Lovrić", "Vidović", "Bošnjak", "Galić", "Kos", "Rukavina",
                 "Brkić", "Klarić", "Lukić", "Dujmović", "Mikulić", "Bašić", "Ivanović", "Jelić",
                 "Matković", "Zorić", "Pranjić", "Herceg", "Kolar", "Pavičić", "Filipović", "Bubalo",
                 "Mandić", "Ćosić", "Golubić", "Ivić", "Marušić"],
    },
    {
        "id": "uruguay", "name": "Uruguay", "short": "URU", "country": "Uruguay", "flag": "uruguay",
        "primary_color": "#7CB9E8", "secondary_color": "#FFFFFF", "formation": "4-4-2", "rating": 79,
        "kit": {"shorts_color": "#111111", "socks_color": "#111111", "trim_color": "#111111", "number_color": "#111111"},
        "skin": [2, 4, 2, 1, 0, 0],
        "first": ["Matías", "Nicolás", "Agustín", "Facundo", "Federico", "Gastón", "Joaquín", "Mauricio",
                  "Rodrigo", "Santiago", "Sebastián", "Gonzalo", "Martín", "Bruno", "Emiliano", "Franco",
                  "Leandro", "Marcelo", "Ramiro", "Ignacio", "Thiago", "Valentín"],
        "last": ["González", "Fernández", "Sosa", "Méndez", "Acosta", "Cabrera", "Olivera", "Ferreira",
                 "Correa", "Benítez", "Rivero", "Viera", "Machado", "Larrosa", "Píriz", "Barrios", "Morales",
                 "Techera", "Nieves", "Cardozo", "Bueno", "Fagúndez", "Olveira", "Pintos", "Laborda",
                 "Silveira", "Bentos", "Curbelo", "Duarte", "Medina", "Núñez Ferro", "Sarasola", "Taborda"],
    },
    {
        "id": "colombia", "name": "Colombia", "short": "COL", "country": "Colombia", "flag": "colombia",
        "primary_color": "#FCD116", "secondary_color": "#003893", "formation": "4-2-3-1", "rating": 78,
        "kit": {"shorts_color": "#003893", "socks_color": "#FFFFFF", "trim_color": "#CE1126", "number_color": "#003893"},
        "skin": [0, 2, 3, 2, 2, 1],
        "first": ["Juan", "Carlos", "Andrés", "Jhon", "Daniel", "Camilo", "Sebastián", "Alejandro", "Felipe",
                  "Julián", "Esteban", "Cristian", "Jhonatan", "Brayan", "Kevin", "Stiven", "Óscar",
                  "Mauricio", "Gustavo", "Jaime", "Hernán", "Fabián", "Yeison", "Wílder"],
        "last": ["Ramírez", "Gómez", "Moreno", "Castro", "Palacios", "Restrepo", "Ocampo", "Giraldo", "Henao",
                 "Zuluaga", "Mejía", "Londoño", "Betancur", "Cárdenas", "Velásquez", "Agudelo", "Salazar",
                 "Arango", "Correa", "Rojas", "Pérez", "Herrera", "Hurtado", "Cortés", "Lozano", "Vargas",
                 "Ortiz", "Quiñones", "Angulo", "Banguero", "Riascos", "Rentería", "Carabalí", "Viveros",
                 "Hinestroza", "Montaño", "Valoyes", "Lasso", "Murcia"],
    },
    {
        "id": "marruecos", "name": "Marruecos", "short": "MAR", "country": "Marruecos", "flag": "marruecos",
        "primary_color": "#C1272D", "secondary_color": "#006233", "formation": "4-3-3", "rating": 78,
        "kit": {"shorts_color": "#006233", "socks_color": "#C1272D", "trim_color": "#006233"},
        "skin": [0, 2, 4, 2, 0, 0],
        "first": ["Mohamed", "Hamza", "Ayoub", "Anas", "Amine", "Bilal", "Selim", "Walid", "Karim", "Mehdi",
                  "Zakaria", "Ismail", "Adil", "Reda", "Tarik", "Omar", "Nabil", "Rachid", "Soufiane",
                  "Imran", "Yahya", "Othmane", "Saad", "Ilias", "Driss"],
        "last": ["El Amrani", "Benali", "Alaoui", "Bennani", "Tazi", "Berrada", "Chraibi", "El Fassi",
                 "Lahlou", "Ouazzani", "Bouzid", "El Mansouri", "Kabbaj", "Naciri", "Saidi", "Fikri",
                 "Benjelloun", "Tahiri", "Lamrani", "Bensaid", "Ouali", "Belkadi", "El Ouardi", "Bouchta",
                 "Moutaouakil", "Zemmouri", "Bahja", "Lamrabet", "Raji", "Sabri", "Bourass", "Kettani",
                 "Ennaji", "El Hilali", "Benabdallah", "Chadli", "Mekouar", "Filali", "Guessous", "Laraki",
                 "Skalli", "Jaidi", "Rhazi", "Bouziane"],
    },
    {
        "id": "senegal", "name": "Senegal", "short": "SEN", "country": "Senegal", "flag": "senegal",
        "primary_color": "#FFFFFF", "secondary_color": "#00853F", "formation": "4-4-2", "rating": 77,
        "kit": {"shorts_color": "#FFFFFF", "socks_color": "#FFFFFF", "trim_color": "#00853F", "number_color": "#00853F"},
        "skin": [0, 0, 0, 1, 3, 4],
        "first": ["Moussa", "Ibrahima", "Abdoulaye", "Mamadou", "Cheikh", "Ousmane", "Alioune", "Lamine",
                  "Babacar", "Modou", "Malick", "Seydou", "Boubacar", "Saliou", "Djibril", "Youssouf",
                  "Khalifa", "Serigne", "Samba", "Omar", "Mansour", "Pathé", "Insa", "Aliou"],
        "last": ["Diop", "Ndiaye", "Fall", "Sow", "Faye", "Diallo", "Sy", "Seck", "Thiam", "Dieng", "Diagne",
                 "Mbaye", "Ndao", "Sall", "Camara", "Wade", "Badji", "Dia", "Lo", "Tall", "Mbengue", "Ndour",
                 "Gaye", "Samb", "Kébé", "Cissokho", "Goudiaby", "Bodian", "Dramé", "Diakhaté", "Manga",
                 "Tine", "Ngom", "Ndoye", "Diakité", "Sylla", "Faty", "Djiba", "Mbodj"],
    },
    {
        "id": "mexico", "name": "México", "short": "MEX", "country": "México", "flag": "mexico",
        "primary_color": "#006847", "secondary_color": "#FFFFFF", "formation": "4-3-3", "rating": 77,
        "kit": {"shorts_color": "#FFFFFF", "socks_color": "#CE1126", "trim_color": "#CE1126"},
        "skin": [0, 2, 4, 3, 0, 0],
        "first": ["José", "Juan", "Luis", "Carlos", "Jesús", "Miguel", "Jorge", "Rafael", "Andrés", "Diego",
                  "Eduardo", "Érick", "Rodolfo", "Uriel", "Jonathan", "Israel", "Alan", "Gerardo", "César",
                  "Fernando", "Ricardo", "Iván", "Óscar", "Emilio", "Santiago", "Arturo"],
        "last": ["García", "Martínez", "López", "González", "Rodríguez", "Pérez", "Ramírez", "Flores", "Gómez",
                 "Torres", "Díaz", "Vázquez", "Cruz", "Morales", "Reyes", "Gutiérrez", "Ortiz", "Ruiz",
                 "Mendoza", "Castillo", "Moreno", "Romero", "Medina", "Aguilar", "Vargas", "Juárez",
                 "Domínguez", "Guzmán", "Salazar", "Rojas", "Contreras", "Luna", "Ortega", "Delgado",
                 "Cervantes", "Estrada", "Cortés", "Ibarra", "Rangel", "Navarro", "Valdez", "Fuentes",
                 "Campos", "Mejía", "Soto", "Carrillo", "Robles", "Bautista", "Zamora", "Pineda",
                 "Villanueva", "Esquivel", "Trejo", "Cabrera"],
    },
    {
        "id": "japon", "name": "Japón", "short": "JPN", "country": "Japón", "flag": "japon",
        "primary_color": "#1B2F6E", "secondary_color": "#FFFFFF", "formation": "4-2-3-1", "rating": 76,
        "kit": {"shorts_color": "#FFFFFF", "socks_color": "#1B2F6E", "trim_color": "#C8102E"},
        "skin": [3, 4, 1, 0, 0, 0],
        "hair": ["#0a0908", "#100c09", "#1a120b", "#0a0908"],
        "first": ["Haruto", "Yuto", "Sota", "Riku", "Kaito", "Kenta", "Shota", "Yuki", "Ryota", "Naoki",
                  "Shun", "Tatsuya", "Yusuke", "Kosuke", "Ayumu", "Ren", "Sho", "Taiga", "Hayato", "Keita",
                  "Masato", "Tomoya", "Makoto", "Akira", "Koki", "Haruki", "Itsuki", "Sora", "Yuma", "Kohei"],
        "last": ["Sato", "Takahashi", "Watanabe", "Yamamoto", "Kobayashi", "Kato", "Yamada", "Sasaki",
                 "Yamaguchi", "Matsumoto", "Inoue", "Kimura", "Hayashi", "Shimizu", "Yamazaki", "Mori", "Abe",
                 "Ikeda", "Hashimoto", "Yamashita", "Ishikawa", "Fujita", "Ogawa", "Goto", "Okada",
                 "Hasegawa", "Murakami", "Kondo", "Ishii", "Saito", "Sakamoto", "Aoki", "Fujii", "Nishimura",
                 "Fukuda", "Ota", "Fujiwara", "Okamoto", "Matsuda", "Nakagawa", "Nakano", "Harada", "Tamura",
                 "Takeuchi", "Kaneko", "Wada", "Ishida", "Hara", "Shibata", "Kudo", "Yokoyama", "Miyazaki"],
    },
]


def make_team(nation: dict, rng: random.Random) -> dict:
    roles = LINEUPS[nation["formation"]]
    used_numbers = set()
    used_first = set()
    used_last = set()
    players = []
    star = rng.choice([i for i, r in enumerate(roles) if r in ("ST", "AM", "RW", "LW", "CM")])
    for i, role in enumerate(roles):
        while True:
            first = rng.choice(nation["first"])
            last = rng.choice(nation["last"])
            full = f"{first} {last}"
            if first not in used_first and last not in used_last and full not in BLOCKED:
                break
        used_first.add(first)
        used_last.add(last)
        number = next((n for n in NUMBERS[role] if n not in used_numbers), None)
        while number is None or number in used_numbers:
            number = rng.randint(12, 23)
        used_numbers.add(number)
        rating = nation["rating"] + rng.randint(-4, 3) + (6 if i == star else 0)
        skin = rng.choices(range(6), weights=nation["skin"])[0]
        look = {"skin": skin}
        if "hair" in nation:
            look["hair_color"] = rng.choice(nation["hair"])
        players.append({"name": full, "number": number, "position": role, "rating": min(rating, 92), "look": look})
    team = {k: nation[k] for k in ("id", "name", "short", "country", "flag", "primary_color",
                                   "secondary_color", "formation", "kit")}
    team["players"] = players
    return team


def main() -> None:
    rng = random.Random(20261219)
    teams = [make_team(n, rng) for n in NATIONS]
    data = {
        "data_version": "1.0",
        "note": "Selecciones con jugadores inventados (tools/make_nations.py). Cualquier parecido con "
                "personas reales es casualidad. Colores nacionales; sin escudos de federación.",
        "teams": teams,
    }
    with open(OUT, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=1)
        f.write("\n")
    for t in teams:
        names = ", ".join(f"{p['number']} {p['name']} ({p['position']} {p['rating']})" for p in t["players"])
        print(f"{t['short']}: {names}")


if __name__ == "__main__":
    main()
