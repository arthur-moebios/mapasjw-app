# O ML Kit (leitor de QR) cria estas classes por reflexão, pelo construtor vazio.
# A regra que vem na biblioteca guarda a classe, mas o R8 atual tira o construtor, e o
# leitor não abre só na versão de lançamento. A prova app-lancamento.yml confere.
-keep class * implements com.google.firebase.components.ComponentRegistrar {
    <init>();
}
