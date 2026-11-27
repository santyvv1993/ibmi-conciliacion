import com.ibm.as400.access.AS400;
import com.ibm.as400.access.AS400Message;
import com.ibm.as400.access.CommandCall;
import com.ibm.as400.access.IFSFileInputStream;
import com.ibm.as400.access.IFSFileOutputStream;

import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.sql.Connection;
import java.sql.DriverManager;
import java.sql.ResultSet;
import java.sql.ResultSetMetaData;
import java.sql.Statement;
import java.util.Arrays;
import java.util.Properties;

/**
 * Cliente mínimo de PUB400 sobre los servidores nativos de IBM i (JTOpen).
 * Ejecuta CL, corre SQL y mueve archivos al IFS. No usa FTP ni 5250.
 *
 * Credenciales: D:/hermes/agente/pub400.txt  (usuario=, clave=, biblioteca=)
 *
 * uso:
 *   java -cp jt400.jar Pub400 cmd "CHGCURLIB SANTYVV1"
 *   java -cp jt400.jar Pub400 sql "select * from CONCILIA"
 *   java -cp jt400.jar Pub400 cpytosrc qrpglesrc/CONCSRV.rpgle QRPGLESRC CONCSRV
 *   java -cp jt400.jar Pub400 sqlfile sql/01-esquema.sql
 *   java -cp jt400.jar Pub400 get /home/SANTYVV/x.txt
 */
public class Pub400 {

    static String user, pass, lib;
    static final String CRED = "D:/hermes/agente/pub400.txt";

    public static void main(String[] args) throws Exception {
        cargar();
        if (args.length == 0) { uso(); return; }
        switch (args[0]) {
            case "cmd":      cmd(join(args)); break;
            case "sql":      sql(join(args)); break;
            case "sqlfile":  sqlfile(args[1]); break;
            case "cpytosrc": cpytosrc(args[1], args[2], args[3]); break;
            case "put":      put(args[1], args[2]); break;
            case "get":      get(args[1]); break;
            default: uso();
        }
    }

    static String join(String[] a) { return String.join(" ", Arrays.copyOfRange(a, 1, a.length)); }

    static void cargar() throws Exception {
        Path p = Paths.get(CRED);
        if (!Files.exists(p)) throw new IllegalStateException("falta " + CRED);
        Properties props = new Properties();
        for (String l : Files.readAllLines(p)) {
            int i = l.indexOf('=');
            if (i > 0) props.setProperty(l.substring(0, i).trim().toLowerCase(), l.substring(i + 1).trim());
        }
        user = props.getProperty("usuario");
        pass = props.getProperty("clave");
        lib = props.getProperty("biblioteca", user + "1");
    }

    static AS400 conexion() { return new AS400("pub400.com", user, pass); }

    /** Ejecuta un comando CL y devuelve true si terminó sin error. */
    static boolean cmd(String comando) throws Exception {
        AS400 sys = conexion();
        try {
            CommandCall cc = new CommandCall(sys, comando);
            boolean ok = cc.run();
            System.out.println((ok ? "[OK]    " : "[FALLO] ") + comando);
            for (AS400Message m : cc.getMessageList()) {
                System.out.println("        " + m.getID() + ": " + m.getText());
                String ayuda = m.getHelp();
                if (!ok && ayuda != null) System.out.println("        " + ayuda.replaceAll("\\s+", " ").trim());
            }
            return ok;
        } finally {
            sys.disconnectAllServices();
        }
    }

    static Connection jdbc() throws Exception {
        Class.forName("com.ibm.as400.access.AS400JDBCDriver");
        String url = "jdbc:as400://pub400.com/" + lib + ";naming=sql;date format=iso;errors=full;package caches=0";
        return DriverManager.getConnection(url, user, pass);
    }

    static void sql(String consulta) throws Exception {
        try (Connection c = jdbc(); Statement st = c.createStatement()) {
            if (st.execute(consulta)) {
                try (ResultSet rs = st.getResultSet()) {
                    ResultSetMetaData md = rs.getMetaData();
                    int n = md.getColumnCount();
                    StringBuilder h = new StringBuilder();
                    for (int i = 1; i <= n; i++) h.append(String.format("%-24s", md.getColumnLabel(i)));
                    System.out.println(h.toString().stripTrailing());
                    int filas = 0;
                    while (rs.next() && filas < 300) {
                        StringBuilder b = new StringBuilder();
                        for (int i = 1; i <= n; i++) {
                            String v = rs.getString(i);
                            b.append(String.format("%-24s", v == null ? "-" : v));
                        }
                        System.out.println(b.toString().stripTrailing());
                        filas++;
                    }
                    System.out.println("(" + filas + " fila(s))");
                }
            } else {
                System.out.println("filas afectadas: " + st.getUpdateCount());
            }
        }
    }

    static void sqlfile(String ruta) throws Exception {
        String script = Files.readString(Paths.get(ruta));
        StringBuilder sb = new StringBuilder();
        try (Connection c = jdbc(); Statement st = c.createStatement()) {
            int n = 0, errores = 0;
            for (String sentencia : script.split(";\\s*\\r?\\n")) {
                String s = sentencia.replaceAll("(?m)^\\s*--.*$", "").trim();
                if (s.isEmpty()) continue;
                n++;
                try {
                    st.execute(s);
                } catch (Exception e) {
                    errores++;
                    System.out.println("[ERROR] " + primerRenglon(s) + "\n        " + e.getMessage());
                }
            }
            System.out.println(n + " sentencia(s), " + errores + " error(es)");
        }
    }

    static String primerRenglon(String s) {
        String[] l = s.split("\\R");
        return l[0].length() > 90 ? l[0].substring(0, 90) + "..." : l[0];
    }

    static void put(String local, String ifs) throws Exception {
        AS400 sys = conexion();
        try (IFSFileOutputStream out = new IFSFileOutputStream(sys, ifs)) {
            out.write(Files.readAllBytes(Paths.get(local)));
        } finally {
            sys.disconnectAllServices();
        }
    }

    /** Sube un archivo local y lo copia a un miembro de un source file. */
    static void cpytosrc(String local, String srcfile, String miembro) throws Exception {
        Path lp = Paths.get(local);
        String ifs = "/home/" + user + "/" + lp.getFileName();
        put(local, ifs);
        System.out.println("subido -> " + ifs);
        cmd("CPYFRMSTMF FROMSTMF('" + ifs + "') TOMBR('/QSYS.LIB/" + lib + ".LIB/"
                + srcfile + ".FILE/" + miembro.toUpperCase() + ".MBR') MBROPT(*REPLACE) CVTDTA(*AUTO)");
    }

    static void get(String ifs) throws Exception {
        AS400 sys = conexion();
        try (IFSFileInputStream in = new IFSFileInputStream(sys, ifs)) {
            byte[] buf = new byte[8192];
            int n;
            while ((n = in.read(buf)) > 0) System.out.write(buf, 0, n);
        } finally {
            sys.disconnectAllServices();
        }
    }

    static void uso() {
        System.out.println("uso: java -cp jt400.jar Pub400 <cmd|sql|sqlfile|cpytosrc|put|get> ...");
    }
}
