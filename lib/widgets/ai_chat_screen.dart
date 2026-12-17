import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:speech_to_text/speech_to_text.dart';

class AIChatScreen extends StatefulWidget {
  const AIChatScreen({Key? key}) : super(key: key);

  @override
  State<AIChatScreen> createState() => _AIChatScreenState();
}

class _AIChatScreenState extends State<AIChatScreen> {
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final List<ChatMessage> _messages = [];
  bool _isListening = false;
  bool _showSendIcon = false;
  late SpeechToText _speechRecognition;

  @override
  void initState() {
    super.initState();
    _messageController.addListener(_onTextChanged);
    _speechRecognition = SpeechToText();

    // Add welcome message
    _addBotMessage("Hi! I'm your AI assistant. How can I help you today?");
  }

  void _onTextChanged() {
    setState(() {
      _showSendIcon = _messageController.text.isNotEmpty;
    });
  }

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _addUserMessage(String message) {
    setState(() {
      _messages.add(
        ChatMessage(text: message, isUser: true, timestamp: DateTime.now()),
      );

      // Auto-scroll to bottom
      _scrollToBottom();
    });

    // Simulate AI response
    _simulateAIResponse(message);
  }

  void _addBotMessage(String message) {
    setState(() {
      _messages.add(
        ChatMessage(text: message, isUser: false, timestamp: DateTime.now()),
      );

      // Auto-scroll to bottom
      _scrollToBottom();
    });
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _simulateAIResponse(String userMessage) {
    // Simulate typing delay
    Future.delayed(const Duration(milliseconds: 500), () {
      String response;

      // Simple response logic based on user input
      if (userMessage.toLowerCase().contains('hello') ||
          userMessage.toLowerCase().contains('hi')) {
        response = "Hello! How can I assist you with your schedule today?";
      } else if (userMessage.toLowerCase().contains('event') ||
          userMessage.toLowerCase().contains('schedule') ||
          userMessage.toLowerCase().contains('calendar')) {
        response =
            "I can help you manage your events. Would you like me to create a new event, check your schedule, or something else?";
      } else if (userMessage.toLowerCase().contains('thank')) {
        response = "You're welcome! Is there anything else you need help with?";
      } else if (userMessage.toLowerCase().contains('create') ||
          userMessage.toLowerCase().contains('add')) {
        response =
            "To create a new event, please provide the title, date, time, and any other details you'd like to include.";
      } else {
        response =
            "I'm here to help with your scheduling needs. You can ask me to create events, check your calendar, or manage your schedule.";
      }

      _addBotMessage(response);
    });
  }

  Future<void> _toggleListening() async {
    if (!_isListening) {
      // Request microphone permission if not already granted
      if (await Permission.microphone.status.isDenied) {
        PermissionStatus status = await Permission.microphone.request();
        if (status.isDenied) {
          _showPermissionDeniedDialog();
          return;
        }
      }

      // Start listening
      setState(() {
        _isListening = true;
      });

      try {
        bool available = await _speechRecognition.initialize(
          onStatus: (status) => print('Speech recognition status: $status'),
          onError: (error) => print('Speech recognition error: $error'),
        );

        if (available) {
          _speechRecognition.listen(
            onResult: (result) {
              setState(() {
                _messageController.text = result.recognizedWords;
                if (result.recognizedWords.isNotEmpty) {
                  _showSendIcon = true;
                }
              });
            },
          );
        }
      } catch (e) {
        print('Error initializing speech recognition: $e');
      }
    } else {
      // Stop listening
      setState(() {
        _isListening = false;
      });

      _speechRecognition.stop();
    }
  }

  void _showPermissionDeniedDialog() {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('Microphone Permission Required'),
          content: const Text(
            'This app needs microphone access to convert your speech to text. '
            'Please grant microphone permission in your device settings.',
          ),
          actions: <Widget>[
            TextButton(
              child: const Text('CANCEL'),
              onPressed: () {
                Navigator.of(context).pop();
              },
            ),
            TextButton(
              child: const Text('OPEN SETTINGS'),
              onPressed: () {
                Navigator.of(context).pop();
                openAppSettings();
              },
            ),
          ],
        );
      },
    );
  }

  void _handleSend() {
    if (_messageController.text.trim().isNotEmpty) {
      _addUserMessage(_messageController.text.trim());
      _messageController.clear();
      setState(() {
        _showSendIcon = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('AI Assistant'),
        backgroundColor: const Color(0xFF1E1E2E),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Container(
        color: const Color(0xFF121212),
        child: Column(
          children: [
            // Chat messages
            Expanded(
              child:
                  _messages.isEmpty
                      ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.smart_toy,
                              size: 64,
                              color: Colors.white.withOpacity(0.5),
                            ),
                            const SizedBox(height: 16),
                            const Text(
                              "Start a conversation with your AI assistant",
                              style: TextStyle(
                                fontSize: 16,
                                color: Colors.white70,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      )
                      : ListView.builder(
                        controller: _scrollController,
                        padding: const EdgeInsets.all(16),
                        itemCount: _messages.length,
                        itemBuilder: (context, index) {
                          final message = _messages[index];
                          return _buildMessageBubble(message);
                        },
                      ),
            ),

            // Input area
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF1E1E2E),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.1),
                    blurRadius: 10,
                    offset: const Offset(0, -5),
                  ),
                ],
              ),
              child: Row(
                children: [
                  // Text input
                  Expanded(
                    child: TextField(
                      controller: _messageController,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        hintText: 'Type a message...',
                        hintStyle: TextStyle(
                          color: Colors.white.withOpacity(0.5),
                        ),
                        filled: true,
                        fillColor: const Color(0xFF2D2D3A),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 12,
                        ),
                      ),
                      maxLines: null,
                      textCapitalization: TextCapitalization.sentences,
                    ),
                  ),

                  // Microphone or Send button
                  Container(
                    margin: const EdgeInsets.only(left: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF6C63FF),
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: IconButton(
                      icon: Icon(
                        _showSendIcon ? Icons.send : Icons.mic,
                        color: Colors.white,
                      ),
                      onPressed: _showSendIcon ? _handleSend : _toggleListening,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessageBubble(ChatMessage message) {
    final isUser = message.isUser;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Row(
        mainAxisAlignment:
            isUser ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!isUser) ...[
            CircleAvatar(
              backgroundColor: const Color(0xFF6C63FF),
              child: const Icon(Icons.smart_toy, color: Colors.white, size: 16),
              radius: 16,
            ),
            const SizedBox(width: 8),
          ],

          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color:
                    isUser ? const Color(0xFF6C63FF) : const Color(0xFF2D2D3A),
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(16),
                  topRight: const Radius.circular(16),
                  bottomLeft: Radius.circular(isUser ? 16 : 4),
                  bottomRight: Radius.circular(isUser ? 4 : 16),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    message.text,
                    style: const TextStyle(color: Colors.white, fontSize: 16),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _formatTime(message.timestamp),
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.7),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ),

          if (isUser) ...[
            const SizedBox(width: 8),
            CircleAvatar(
              backgroundColor: const Color(0xFF6C63FF).withOpacity(0.2),
              child: const Icon(Icons.person, color: Colors.white, size: 16),
              radius: 16,
            ),
          ],
        ],
      ),
    );
  }

  String _formatTime(DateTime timestamp) {
    final hour = timestamp.hour.toString().padLeft(2, '0');
    final minute = timestamp.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }
}

class ChatMessage {
  final String text;
  final bool isUser;
  final DateTime timestamp;

  ChatMessage({
    required this.text,
    required this.isUser,
    required this.timestamp,
  });
}
