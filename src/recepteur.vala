/* Configuration et récepteur rtl_fm */

public class Mode {
    public string libelle;
    public string[] arguments; // arguments de démodulation pour rtl_fm
    public int taux_audio; // fréquence d'échantillonnage (Hz)

    public Mode (string libelle, string demodulation, int taux,
                 int taux_sortie = 0, string[] options = {}) {
        this.libelle = libelle;
        string[] arguments = { "-M", demodulation, "-s", taux.to_string () };
        foreach (unowned string option in options) {
            arguments += option;
        }
        if (taux_sortie > 0) {
            arguments += "-r";
            arguments += taux_sortie.to_string ();
        }
        this.arguments = arguments;
        this.taux_audio = taux_sortie > 0 ? taux_sortie : taux;
    }

    private static Mode[]? liste = null;

    public static unowned Mode[] tous () {
        if (liste == null) {
            liste = {
                new Mode ("FM large (radio FM)", "wbfm", 200000, 48000),
                new Mode ("FM étroite (NFM)", "fm", 16000),
                new Mode ("AM", "am", 12000, 0, { "-E", "dc" }),
                new Mode ("BLU supérieure (USB)", "usb", 12000),
                new Mode ("BLU inférieure (LSB)", "lsb", 12000),
            };
        }
        return liste;
    }

    public static bool valide (int64 mode) {
        return 0 <= mode && mode < tous ().length;
    }
}

public class Favori {
    public double frequence;
    public int mode;
    public string nom;

    public Favori (double frequence, int mode, string nom) {
        this.frequence = frequence;
        this.mode = mode;
        this.nom = nom;
    }
}

public class Config {
    // Valeurs par défaut
    public double frequence = 100.0;
    public int mode = 0;
    public bool gain_auto = true;
    public double gain = 30.0;
    public int squelch = 0;
    public int ppm = 0;
    public double volume = 0.7;
    public GenericArray<Favori> favoris = new GenericArray<Favori> ();
}

const size_t TAILLE_BLOC = 4096; // octets lus à chaque itération

// Mots repérés dans la sortie d'erreur de rtl_fm pour choisir le message affiché
const string[] MOTS_CLES_ERREUR = {
    "fail",
    "error",
    "no supported",
    "usb_claim",
    "busy",
    "not found",
    "aborting",
};

string fichier_config () {
    return Path.build_filename (Environment.get_user_config_dir (), "radio-sdr", "config.json");
}

/* Formate un nombre sans dépendre de la langue du système (point décimal). */
string formater_ascii (string format, double valeur) {
    var tampon = new char[double.DTOSTR_BUF_SIZE];
    return valeur.format (tampon, format);
}

void ecrire_fichier (string fichier, string texte, string description) {
    try {
        var dossier = File.new_for_path (Path.get_dirname (fichier));
        try {
            dossier.make_directory_with_parents ();
        } catch (IOError.EXISTS erreur) {}
        FileUtils.set_contents (fichier, texte);
    } catch (Error erreur) {
        printerr ("Impossible d'enregistrer %s : %s\n", description, erreur.message);
    }
}

// Lecture typée des valeurs JSON : une valeur du mauvais type est ignorée.
Json.Node? valeur_json (Json.Object objet, string cle, Type type) {
    var noeud = objet.get_member (cle);
    if (noeud == null || noeud.get_node_type () != Json.NodeType.VALUE
        || noeud.get_value_type () != type) {
        return null;
    }
    return noeud;
}

bool lire_reel (Json.Object objet, string cle, ref double valeur) {
    // Comme en Python, un entier est accepté là où un réel est attendu
    var noeud = valeur_json (objet, cle, typeof (double)) ?? valeur_json (objet, cle, typeof (int64));
    if (noeud == null) {
        return false;
    }
    valeur = noeud.get_double ();
    return true;
}

bool lire_entier (Json.Object objet, string cle, ref int64 valeur) {
    var noeud = valeur_json (objet, cle, typeof (int64));
    if (noeud == null) {
        return false;
    }
    valeur = noeud.get_int ();
    return true;
}

bool lire_booleen (Json.Object objet, string cle, ref bool valeur) {
    var noeud = valeur_json (objet, cle, typeof (bool));
    if (noeud == null) {
        return false;
    }
    valeur = noeud.get_boolean ();
    return true;
}

bool lire_chaine (Json.Object objet, string cle, ref string valeur) {
    var noeud = valeur_json (objet, cle, typeof (string));
    if (noeud == null) {
        return false;
    }
    valeur = noeud.get_string ();
    return true;
}

Favori? valider_favori (Json.Node noeud) {
    if (noeud.get_node_type () != Json.NodeType.OBJECT) {
        return null;
    }
    var objet = noeud.get_object ();
    double frequence = 0.0;
    int64 mode = 0;
    string nom = "";
    if (!lire_reel (objet, "frequence", ref frequence)
        || !lire_entier (objet, "mode", ref mode)
        || !lire_chaine (objet, "nom", ref nom)
        || !Mode.valide (mode)) {
        return null;
    }
    return new Favori (frequence, (int) mode, nom);
}

Config valider_config (Json.Object donnees) {
    var config = new Config ();
    int64 entier;

    lire_reel (donnees, "frequence", ref config.frequence);
    entier = config.mode;
    if (lire_entier (donnees, "mode", ref entier) && Mode.valide (entier)) {
        config.mode = (int) entier;
    }
    lire_booleen (donnees, "gain_auto", ref config.gain_auto);
    lire_reel (donnees, "gain", ref config.gain);
    entier = config.squelch;
    if (lire_entier (donnees, "squelch", ref entier)) {
        config.squelch = (int) entier;
    }
    entier = config.ppm;
    if (lire_entier (donnees, "ppm", ref entier)) {
        config.ppm = (int) entier;
    }
    lire_reel (donnees, "volume", ref config.volume);

    var favoris = donnees.get_member ("favoris");
    if (favoris != null && favoris.get_node_type () == Json.NodeType.ARRAY) {
        favoris.get_array ().foreach_element ((tableau, indice, noeud) => {
            var favori = valider_favori (noeud);
            if (favori != null) {
                config.favoris.add (favori);
            }
        });
    }
    return config;
}

Config charger_config () {
    try {
        string texte;
        FileUtils.get_contents (fichier_config (), out texte);
        var analyseur = new Json.Parser ();
        analyseur.load_from_data (texte);
        var racine = analyseur.get_root ();
        if (racine != null && racine.get_node_type () == Json.NodeType.OBJECT) {
            return valider_config (racine.get_object ());
        }
    } catch (Error erreur) {}
    return new Config ();
}

void enregistrer_config (Config config) {
    var b = new Json.Builder ();
    b.begin_object ();
    b.set_member_name ("frequence").add_double_value (config.frequence);
    b.set_member_name ("mode").add_int_value (config.mode);
    b.set_member_name ("gain_auto").add_boolean_value (config.gain_auto);
    b.set_member_name ("gain").add_double_value (config.gain);
    b.set_member_name ("squelch").add_int_value (config.squelch);
    b.set_member_name ("ppm").add_int_value (config.ppm);
    b.set_member_name ("volume").add_double_value (config.volume);
    b.set_member_name ("favoris").begin_array ();
    foreach (var favori in config.favoris) {
        b.begin_object ();
        b.set_member_name ("frequence").add_double_value (favori.frequence);
        b.set_member_name ("mode").add_int_value (favori.mode);
        b.set_member_name ("nom").add_string_value (favori.nom);
        b.end_object ();
    }
    b.end_array ();
    b.end_object ();

    var generateur = new Json.Generator ();
    generateur.pretty = true;
    generateur.indent = 2;
    generateur.set_root (b.get_root ());
    ecrire_fichier (fichier_config (), generateur.to_data (null), "la configuration");
}

// Récepteur
string[] commande_rtl_fm (Config config) {
    string[] commande = {
        "rtl_fm",
        "-f",
        ((int64) Math.round (config.frequence * 1e6)).to_string (),
    };
    foreach (unowned string argument in Mode.tous ()[config.mode].arguments) {
        commande += argument;
    }
    commande += "-p";
    commande += config.ppm.to_string ();
    if (!config.gain_auto) {
        commande += "-g";
        commande += formater_ascii ("%.1f", config.gain);
    }
    if (config.squelch > 0) {
        commande += "-l";
        commande += config.squelch.to_string ();
    }
    commande += "-";
    return commande;
}

string[] commande_pacat (int taux_audio) {
    return {
        "pacat",
        "--playback",
        "--raw",
        "--format=s16le",
        "--rate=%d".printf (taux_audio),
        "--channels=1",
        "--latency-msec=100",
        "--client-name=Radio SDR",
        "--stream-name=Écoute",
    };
}

string choisir_message_erreur (string[] lignes) {
    for (int i = lignes.length - 1; i >= 0; i--) {
        var minuscules = lignes[i].down ();
        foreach (unowned string mot in MOTS_CLES_ERREUR) {
            if (mot in minuscules) {
                return lignes[i];
            }
        }
    }
    return lignes.length > 0 ? lignes[lignes.length - 1] : "rtl_fm s'est arrêté";
}

public class Recepteur : Object {
    public signal void niveau (double valeur);
    public signal void erreur (string message);

    public double volume = 0.7; // lu par le fil de pompage

    private Subprocess? rtl = null;
    private Subprocess? sortie = null;
    private Thread<void*>? fil = null;
    private Thread<void*>? fil_erreurs = null;
    // Annulée à l'arrêt : débloque les lectures/écritures des fils
    private Cancellable? annulation = null;

    public bool demarrer (Config config) {
        arreter ();
        string programme = "rtl_fm";
        try {
            rtl = new Subprocess.newv (commande_rtl_fm (config),
                                       SubprocessFlags.STDOUT_PIPE | SubprocessFlags.STDERR_PIPE);
            programme = "pacat";
            sortie = new Subprocess.newv (commande_pacat (Mode.tous ()[config.mode].taux_audio),
                                          SubprocessFlags.STDIN_PIPE);
        } catch (Error e) {
            arreter ();
            if (e is SpawnError.NOENT) {
                erreur ("Programme introuvable : %s".printf (programme));
            } else {
                erreur (e.message);
            }
            return false;
        }

        var annulation = new Cancellable ();
        this.annulation = annulation;
        var entree = rtl.get_stdout_pipe ();
        var sortie_audio = sortie.get_stdin_pipe ();
        var processus = rtl;
        fil = new Thread<void*> ("pompe", () => {
            pomper (entree, sortie_audio, annulation);
            return null;
        });
        fil_erreurs = new Thread<void*> ("erreurs", () => {
            surveiller_stderr (processus, annulation);
            return null;
        });
        return true;
    }

    private void signaler_niveau (double valeur) {
        Idle.add (() => {
            niveau (valeur);
            return Source.REMOVE;
        });
    }

    private void pomper (InputStream entree, OutputStream sortie, Cancellable annulation) {
        var tampon = new uint8[TAILLE_BLOC];
        int16* echantillons = (int16*) tampon;
        int compteur = 0;
        while (!annulation.is_cancelled ()) {
            ssize_t lus;
            try {
                lus = entree.read (tampon, annulation);
            } catch (Error e) {
                break;
            }
            if (lus <= 0) {
                break;
            }
            size_t taille = (size_t) lus & ~1; // nombre pair d'octets
            size_t nombre = taille / 2;
            float volume = (float) this.volume;
            double somme = 0.0;
            for (size_t i = 0; i < nombre; i++) {
                float valeur = ((float) echantillons[i] * volume).clamp (-32768f, 32767f);
                echantillons[i] = (int16) valeur;
                somme += (double) valeur * valeur;
            }
            try {
                sortie.write_all (tampon[0:taille], null, annulation);
            } catch (Error e) {
                break;
            }
            compteur++;
            if (compteur % 4 == 0 && nombre > 0) {
                double efficace = Math.sqrt (somme / nombre) / 32768.0;
                signaler_niveau (double.min (1.0, efficace * 3.0));
            }
        }
        signaler_niveau (0.0);
    }

    private void surveiller_stderr (Subprocess processus, Cancellable annulation) {
        var flux = new DataInputStream (processus.get_stderr_pipe ());
        string[] lignes = {};
        try {
            string? brut;
            while ((brut = flux.read_line (null, annulation)) != null) {
                var ligne = brut.make_valid ().strip ();
                if (ligne != "") {
                    if (lignes.length >= 15) {
                        lignes = lignes[1:lignes.length];
                    }
                    lignes += ligne;
                }
            }
            processus.wait (annulation);
        } catch (Error e) {
            return; // arrêt demandé
        }
        if (annulation.is_cancelled ()) {
            return;
        }
        if (processus.get_if_signaled ()) {
            lignes += "rtl_fm a planté (signal %d)".printf (processus.get_term_sig ());
        }
        var message = choisir_message_erreur (lignes);
        Idle.add (() => {
            // Ignoré si l'écoute a été arrêtée ou relancée entre-temps
            if (!annulation.is_cancelled ()) {
                erreur (message);
            }
            return Source.REMOVE;
        });
    }

    private static void terminer (Subprocess? processus) {
        if (processus == null) {
            return;
        }
        // get_identifier () renvoie null dès que le processus est terminé
        int64 limite = get_monotonic_time () + 2 * TimeSpan.SECOND;
        while (processus.get_identifier () != null && get_monotonic_time () < limite) {
            Thread.usleep (10000);
        }
        if (processus.get_identifier () != null) {
            processus.force_exit ();
        }
    }

    public void arreter () {
        if (annulation != null) {
            annulation.cancel ();
        }
        foreach (var processus in new Subprocess?[] { rtl, sortie }) {
            if (processus != null) {
                processus.send_signal (Posix.Signal.TERM);
            }
        }
        terminer (rtl);
        terminer (sortie);
        if (fil != null) {
            fil.join ();
        }
        if (fil_erreurs != null) {
            fil_erreurs.join ();
        }
        // Les tubes sont fermés à la libération des sous-processus
        rtl = sortie = null;
        fil = fil_erreurs = null;
        annulation = null;
    }
}

