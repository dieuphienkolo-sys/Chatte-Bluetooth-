import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:nearby_connections/nearby_connections.dart';
import 'package:permission_handler/permission_handler.dart';

void main() => runApp(const MyApp());

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Chat hors ligne',
      theme: ThemeData(colorSchemeSeed: Colors.teal, useMaterial3: true),
      home: const ChatPage(),
    );
  }
}

class ChatPage extends StatefulWidget {
  const ChatPage({super.key});

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final String serviceId = 'com.example.chathorsligne';
  final Strategy strategy = Strategy.P2P_CLUSTER;

  final TextEditingController pseudoCtrl = TextEditingController();
  final TextEditingController messageCtrl = TextEditingController();

  final Map<String, String> connectes = {};
  final List<String> messages = [];

  String monNom = '';
  String statut = 'Pas encore démarré';
  bool demarre = false;

  Future<void> demanderPermissions() async {
    await [
      Permission.location,
      Permission.bluetooth,
      Permission.bluetoothAdvertise,
      Permission.bluetoothConnect,
      Permission.bluetoothScan,
      Permission.nearbyWifiDevices,
    ].request();
  }

  String afficher(String nom) => nom.split('#').first;

  void quandConnexionDemandee(String id, ConnectionInfo info) {
    connectes[id] = info.endpointName;
    Nearby().acceptConnection(
      id,
      onPayLoadRecieved: (endpointId, payload) {
        if (payload.type == PayloadType.BYTES && payload.bytes != null) {
          final texte = utf8.decode(payload.bytes!);
          final nom = afficher(connectes[endpointId] ?? 'Inconnu');
          setState(() => messages.add('$nom : $texte'));
        }
      },
      onPayloadTransferUpdate: (endpointId, update) {},
    );
  }

  void quandResultat(String id, Status status) {
    setState(() {
      if (status == Status.CONNECTED) {
        statut = 'Connecté à ${connectes.length} personne(s)';
      } else {
        connectes.remove(id);
        statut = 'Connexion échouée, on réessaie...';
      }
    });
  }

  void quandDeconnecte(String id) {
    setState(() {
      connectes.remove(id);
      statut = 'Connecté à ${connectes.length} personne(s)';
    });
  }

  Future<void> demarrer() async {
    final pseudo =
        pseudoCtrl.text.trim().isEmpty ? 'Anonyme' : pseudoCtrl.text.trim();
    monNom = '$pseudo#${Random().nextInt(9000) + 1000}';

    await demanderPermissions();

    try {
      await Nearby().startAdvertising(
        monNom,
        strategy,
        onConnectionInitiated: quandConnexionDemandee,
        onConnectionResult: quandResultat,
        onDisconnected: quandDeconnecte,
        serviceId: serviceId,
      );

      await Nearby().startDiscovery(
        monNom,
        strategy,
        onEndpointFound: (id, nom, sid) {
          if (monNom.compareTo(nom) < 0) {
            Nearby().requestConnection(
              monNom,
              id,
              onConnectionInitiated: quandConnexionDemandee,
              onConnectionResult: quandResultat,
              onDisconnected: quandDeconnecte,
            );
          }
        },
        onEndpointLost: (id) {},
        serviceId: serviceId,
      );

      setState(() {
        demarre = true;
        statut = 'En recherche de personnes proches...';
      });
    } catch (e) {
      setState(() => statut = 'Erreur : $e');
    }
  }

  void envoyer() {
    final texte = messageCtrl.text.trim();
    if (texte.isEmpty || connectes.isEmpty) return;

    final donnees = Uint8List.fromList(utf8.encode(texte));
    for (final id in connectes.keys) {
      Nearby().sendBytesPayload(id, donnees);
    }
    setState(() => messages.add('Moi : $texte'));
    messageCtrl.clear();
  }

  @override
  void dispose() {
    Nearby().stopAdvertising();
    Nearby().stopDiscovery();
    Nearby().stopAllEndpoints();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Chat hors ligne')),
      body: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            if (!demarre) ...[
              TextField(
                controller: pseudoCtrl,
                decoration: const InputDecoration(
                  labelText: 'Ton pseudo',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: demarrer,
                child: const Text('Démarrer'),
              ),
            ],
            const SizedBox(height: 8),
            Text(statut),
            const Divider(),
            Expanded(
              child: ListView.builder(
                itemCount: messages.length,
                itemBuilder: (context, i) => ListTile(
                  dense: true,
                  title: Text(messages[i]),
                ),
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: messageCtrl,
                    decoration: const InputDecoration(
                      hintText: 'Écris un message...',
                      border: OutlineInputBorder(),
                    ),
                    onSubmitted: (_) => envoyer(),
                  ),
                ),
                IconButton(
                  onPressed: envoyer,
                  icon: const Icon(Icons.send),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
