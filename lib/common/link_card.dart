import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'links.dart';

/// 노션 북마크처럼 링크 밑에 붙는 작은 카드: 사이트 제목 + 도메인
class LinkCard extends StatelessWidget {
  const LinkCard({super.key, required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ListenableBuilder(
      listenable: LinkPreviews.instance,
      builder: (context, _) {
        final meta = LinkPreviews.instance.get(url);
        return Tooltip(
          message: url,
          waitDuration: const Duration(milliseconds: 600),
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: () => openUrl(url),
              child: Container(
                margin: const EdgeInsets.only(top: JbSpace.s),
                padding: const EdgeInsets.symmetric(
                  horizontal: JbSpace.m,
                  vertical: JbSpace.s,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(JbRadius.button),
                  border: Border.all(color: c.divider),
                ),
                child: Row(
                  children: [
                    Icon(Icons.link, size: 14, color: c.textMuted),
                    const SizedBox(width: JbSpace.s),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            meta?.title ?? '불러오는 중…',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: JbText.caption.copyWith(
                              color: c.text,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            meta?.host ?? shortUrl(url),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: JbText.caption.copyWith(
                              fontSize: 10.5,
                              color: c.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
