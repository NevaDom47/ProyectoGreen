import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../services/chat_service.dart';
import '../theme/app_theme.dart';
import '../widgets/skeleton_loading.dart';

class ChatListScreen extends StatefulWidget {
  const ChatListScreen({super.key});

  @override
  State<ChatListScreen> createState() => _ChatListScreenState();
}

class _ChatListScreenState extends State<ChatListScreen> {
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 1500), () {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    });
  }

  String _searchQuery = '';

  List<Map<String, dynamic>> _getFilteredChats(
    List<Map<String, dynamic>> allChats,
    String filterType,
  ) {
    final q = _searchQuery.toLowerCase().trim();
    return allChats.where((c) {
      bool matchesSearch = true;
      if (q.isNotEmpty) {
        final name = c['name'].toString().toLowerCase();
        final msg = c['message'].toString().toLowerCase();
        matchesSearch = name.contains(q) || msg.contains(q);
      }

      bool matchesFilter = true;
      if (filterType == 'No leídos') {
        matchesFilter = (c['unread'] ?? 0) > 0;
      } else if (filterType == 'Negociaciones') {
        matchesFilter = c['hasPendingNegotiation'] == true;
      }

      return matchesSearch && matchesFilter;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final bgColor = isDark ? const Color(0xFF0f231d) : const Color(0xFFf5f8f7);
    // The design shows the main container as white in light mode. Let's adapt that.
    final cardColor = isDark ? const Color(0xFF0f231d) : Colors.white;

    return Scaffold(
      backgroundColor: bgColor,
      body: SafeArea(
        child: DefaultTabController(
          length: 3,
          child: Container(
            color: cardColor,
            child: Column(
              children: [
                _buildHeader(theme, isDark, cardColor),
                _buildSearchBar(theme, isDark),
                TabBar(
                  labelColor: theme.colorScheme.primary,
                  unselectedLabelColor: Colors.grey,
                  indicatorColor: theme.colorScheme.primary,
                  indicatorWeight: 3,
                  labelStyle: const TextStyle(fontWeight: FontWeight.bold),
                  unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.normal),
                  tabs: const [
                    Tab(text: 'Chats'),
                    Tab(text: 'No leídos'),
                    Tab(text: 'Negociaciones'),
                  ],
                ),
                Expanded(
                  child: ValueListenableBuilder<List<Map<String, dynamic>>>(
                    valueListenable: ChatService.instance.chatsNotifier,
                    builder: (context, allChats, _) {
                      return ValueListenableBuilder<Set<String>>(
                        valueListenable: ChatService.instance.blockedChatKeysNotifier,
                        builder: (context, _, _) {
                          return TabBarView(
                            children: [
                              _buildChatListContent(
                                _getFilteredChats(allChats, 'Chats'),
                                theme,
                                isDark,
                              ),
                              _buildChatListContent(
                                _getFilteredChats(allChats, 'No leídos'),
                                theme,
                                isDark,
                              ),
                              _buildChatListContent(
                                _getFilteredChats(allChats, 'Negociaciones'),
                                theme,
                                isDark,
                              ),
                            ],
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(ThemeData theme, bool isDark, Color bgColor) {
    return Container(
      color: bgColor,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: IconButton(
              icon: Icon(Icons.arrow_back, color: isDark ? Colors.white : Colors.black87),
              onPressed: () {
                if (Navigator.of(context).canPop()) {
                  context.pop();
                } else {
                  context.go('/home');
                }
              },
            ),
          ),
          Text(
            'Mensajes',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchBar(ThemeData theme, bool isDark) {
    final searchBgColor = isDark ? theme.colorScheme.primary.withValues(alpha: 0.2) : theme.colorScheme.primary.withValues(alpha: 0.05);

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Container(
        height: 44,
        decoration: BoxDecoration(
          color: searchBgColor,
          borderRadius: BorderRadius.circular(12),
        ),
        child: TextField(
          onChanged: (val) {
            setState(() {
              _searchQuery = val;
            });
          },
          style: TextStyle(color: isDark ? Colors.white : Colors.black87),
          decoration: InputDecoration(
            hintText: 'Buscar conversaciones...',
            hintStyle: TextStyle(
              color: theme.colorScheme.primary.withValues(alpha: 0.5),
              fontSize: 15,
            ),
            prefixIcon: Icon(Icons.search, color: theme.colorScheme.primary.withValues(alpha: 0.6)),
            border: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
        ),
      ),
    );
  }

  Widget _buildChatListContent(List<Map<String, dynamic>> chats, ThemeData theme, bool isDark) {
    if (_isLoading) {
      return ListView.builder(
        itemCount: 6,
        padding: const EdgeInsets.only(bottom: 20, top: 8),
        itemBuilder: (context, index) {
          return const SkeletonListTile();
        },
      );
    }

    if (chats.isEmpty) {
      return Center(
        child: Text(
          'No hay coincidencias',
          style: TextStyle(color: isDark ? Colors.grey[500] : Colors.grey[400]),
        ),
      );
    }
    return ListView.builder(
      itemCount: chats.length,
      padding: const EdgeInsets.only(bottom: 20, top: 8),
      itemBuilder: (context, index) {
        return _buildChatItem(chats[index], theme, isDark);
      },
    );
  }

  Widget _buildChatItem(Map<String, dynamic> chat, ThemeData theme, bool isDark) {
    final isBlocked = ChatService.instance.isBlocked(
      chatId: chat['id']?.toString(),
      counterpartName: chat['name']?.toString(),
    );
    final isCancelled = chat['isCancelled'] == true ||
        ChatService.instance.isNegotiationCancelled(
          chatId: chat['id']?.toString(),
          counterpartName: chat['name']?.toString(),
        );
    final photoUrl = (chat['photoUrl'] ?? chat['img'] ?? '').toString();

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => context.push('/chat-detail', extra: chat),
        highlightColor: theme.colorScheme.primary.withValues(alpha: 0.05),
        splashColor: theme.colorScheme.primary.withValues(alpha: 0.1),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              // Avatar with online indicator
              Stack(
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isBlocked
                            ? AppTheme.functionalError.withValues(alpha: 0.4)
                            : theme.colorScheme.primary.withValues(alpha: 0.2),
                        width: 2,
                      ),
                      image: photoUrl.isNotEmpty
                          ? DecorationImage(
                              image: NetworkImage(photoUrl),
                              fit: BoxFit.cover,
                            )
                          : null,
                    ),
                    child: photoUrl.isEmpty
                        ? Icon(
                            Icons.person_outline,
                            color: theme.colorScheme.primary,
                          )
                        : null,
                  ),
                  if (chat['isOnline'] == true && !isBlocked)
                    Positioned(
                      bottom: 0,
                      right: 0,
                      child: Container(
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          color: Colors.green,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isDark ? const Color(0xFF0f231d) : Colors.white,
                            width: 2,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 16),
              // Chat Content
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Expanded(
                          child: Text(
                            chat['name'],
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: chat['unread'] > 0 ? FontWeight.bold : FontWeight.w500,
                              color: isDark ? Colors.white : Colors.black87,
                            ),
                          ),
                        ),
                        Text(
                          chat['time'],
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: chat['unread'] > 0 ? FontWeight.bold : FontWeight.normal,
                            color: chat['unread'] > 0 ? theme.colorScheme.primary : Colors.grey[500],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                chat['message'],
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: chat['unread'] > 0 ? FontWeight.w500 : FontWeight.normal,
                                  color: chat['unread'] > 0 
                                      ? (isDark ? Colors.grey[300] : Colors.grey[600])
                                      : (isDark ? Colors.grey[400] : Colors.grey[500]),
                                ),
                              ),
                              if (isBlocked ||
                                  isCancelled ||
                                  chat['hasPendingNegotiation'] == true) ...[
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: [
                                    if (isBlocked)
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: AppTheme.functionalError.withValues(alpha: 0.12),
                                          borderRadius: BorderRadius.circular(6),
                                          border: Border.all(
                                            color: AppTheme.functionalError.withValues(alpha: 0.35),
                                          ),
                                        ),
                                        child: const Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons.block_rounded,
                                              size: 12,
                                              color: AppTheme.functionalError,
                                            ),
                                            SizedBox(width: 4),
                                            Flexible(
                                              child: Text(
                                                'Bloqueado',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.bold,
                                                  color: AppTheme.functionalError,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    if (isCancelled && !isBlocked)
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: AppTheme.functionalError.withValues(alpha: 0.12),
                                          borderRadius: BorderRadius.circular(6),
                                          border: Border.all(
                                            color: AppTheme.functionalError.withValues(alpha: 0.35),
                                          ),
                                        ),
                                        child: const Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons.cancel_outlined,
                                              size: 12,
                                              color: AppTheme.functionalError,
                                            ),
                                            SizedBox(width: 4),
                                            Flexible(
                                              child: Text(
                                                'Negociación cancelada',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.bold,
                                                  color: AppTheme.functionalError,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    if (chat['hasPendingNegotiation'] == true)
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: theme.colorScheme.primary.withValues(alpha: 0.1),
                                          borderRadius: BorderRadius.circular(6),
                                          border: Border.all(
                                            color: theme.colorScheme.primary.withValues(alpha: 0.3),
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(Icons.handshake, size: 12, color: theme.colorScheme.primary),
                                            const SizedBox(width: 4),
                                            Flexible(
                                              child: Text(
                                                'Negociación pendiente',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.bold,
                                                  color: theme.colorScheme.primary,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (chat['unread'] > 0)
                          Container(
                            margin: const EdgeInsets.only(left: 8, top: 2),
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.primary,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            constraints: const BoxConstraints(minWidth: 20),
                            child: Text(
                              chat['unread'].toString(),
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          )
                        else if (chat['isRead'] == true)
                          Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: Icon(
                              Icons.done_all,
                              size: 16,
                              color: theme.colorScheme.primary.withValues(alpha: 0.5),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
